package com.chaekmeokja.action.application;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Pattern;

import com.chaekmeokja.action.domain.ActionItem;
import com.chaekmeokja.action.domain.ActionItemRepository;
import com.chaekmeokja.action.domain.SuggestionState;
import com.chaekmeokja.action.domain.SuggestionStateRepository;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.event.Idempotency;
import com.chaekmeokja.session.ReviewedSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;

import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.json.JsonMapper;

/**
 * 제안을 골라 저장하거나 넘긴다(ACT-02·03, spec "finish"). 장부는 review 완료와 같다(ADR 0010). 상태 행을 잠가 다시 제안과 겹치지
 * 않게 한다.
 */
@Service
public class ActionFinishService {

	/** 장부의 엔드포인트 이름(spec) */
	static final String FINISH_ENDPOINT = "action-finish";

	private static final Pattern UUID_SHAPE = Pattern
		.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

	private final Sessions sessions;

	private final UserAccounts userAccounts;

	private final SuggestionStateRepository states;

	private final ActionItemRepository items;

	private final Idempotency idempotency;

	private final JsonMapper json;

	private final PolicyProperties policies;

	private final Clock clock;

	private final TransactionTemplate tx;

	ActionFinishService(Sessions sessions, UserAccounts userAccounts, SuggestionStateRepository states,
			ActionItemRepository items, Idempotency idempotency, JsonMapper json, PolicyProperties policies, Clock clock,
			PlatformTransactionManager transactions) {
		this.sessions = sessions;
		this.userAccounts = userAccounts;
		this.states = states;
		this.items = items;
		this.idempotency = idempotency;
		this.json = json;
		this.policies = policies;
		this.clock = clock;
		this.tx = new TransactionTemplate(transactions);
	}

	/**
	 * 고른 제안은 {@code todo}, 나머지는 {@code dismissed}, 상태는 {@code finished}. 이미 마쳤으면 저장한 해보기로 같은 모양을 다시
	 * 만든다(ADR 0010 7번).
	 *
	 * @param accept 고른 제안. 빈 목록이면 넘기기
	 * @throws BusinessException 키가 없거나 UUID가 아니면, 또는 {@code accept}가 어긋나면 422 VALIDATION_FAILED, 같은 키에 다른
	 * 본문이면 422 IDEMPOTENCY_KEY_REUSED, 없거나 남의 세션이면 404, 만드는 중이면 409 SUGGESTION_IN_PROGRESS, 제안이 없으면 409
	 * INVALID_STATE
	 */
	public FinishView finish(String userPublicId, String sessionPublicId, String idempotencyKey,
			List<AcceptedSuggestion> accept) {
		if (idempotencyKey == null || !UUID_SHAPE.matcher(idempotencyKey).matches()) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED,
					Map.of("fields", Map.of("Idempotency-Key", "요청마다 UUID 키를 보내 주세요")));
		}
		long userId = userId(userPublicId);
		Optional<String> replay = idempotency.begin(userId, FINISH_ENDPOINT, idempotencyKey,
				fingerprint(sessionPublicId, accept));
		if (replay.isPresent()) {
			return json.readValue(replay.get(), FinishView.class);
		}
		try {
			return tx.execute(status -> {
				FinishView view = finishLocked(userId, sessionPublicId, accept);
				idempotency.complete(userId, FINISH_ENDPOINT, idempotencyKey, json.writeValueAsString(view));
				return view;
			});
		}
		catch (RuntimeException e) {
			try {
				idempotency.release(userId, FINISH_ENDPOINT, idempotencyKey);
			}
			catch (RuntimeException releaseFailure) {
				e.addSuppressed(releaseFailure);
			}
			throw e;
		}
	}

	/** 처리 트랜잭션 본문(spec 처리 트랜잭션 1~4) */
	private FinishView finishLocked(long userId, String sessionPublicId, List<AcceptedSuggestion> accept) {
		ReviewedSession session = sessions.reviewed(userId, sessionPublicId);
		SuggestionState state = states.lockBySessionId(session.id()).orElse(null);
		String status = state == null ? SuggestionState.NONE : state.status();
		switch (status) {
			case SuggestionState.FINISHED -> {
				return view(items.findBySessionIdAndStatusInAndDeletedAtIsNullOrderBySlotAsc(session.id(),
						List.of(ActionItem.TODO, ActionItem.DONE)));
			}
			case SuggestionState.GENERATING -> throw new BusinessException(ErrorCode.SUGGESTION_IN_PROGRESS);
			case SuggestionState.GENERATED -> {
			}
			default -> throw new BusinessException(ErrorCode.INVALID_STATE);
		}
		List<ActionItem> proposed = items.findBySessionIdAndStatusOrderBySlotAsc(session.id(), ActionItem.PROPOSED);
		Map<Long, String> chosen = chosen(proposed, accept);
		Instant now = clock.instant();
		List<ActionItem> kept = new ArrayList<>();
		for (ActionItem item : proposed) {
			if (chosen.containsKey(item.id())) {
				item.keep(chosen.get(item.id()), now);
				kept.add(item);
			}
			else {
				item.dismiss(now);
			}
		}
		items.flush();
		states.markFinished(session.id(), now);
		kept.sort(Comparator.comparingInt(ActionItem::slot));
		return view(kept);
	}

	/** 검사 3: 고른 제안 ID → 고친 문구(없으면 null) */
	private Map<Long, String> chosen(List<ActionItem> proposed, List<AcceptedSuggestion> accept) {
		if (accept == null || accept.size() > policies.maxActionSuggestions()) {
			throw invalid();
		}
		Map<String, ActionItem> byId = new HashMap<>();
		proposed.forEach(item -> byId.put(item.publicId(), item));
		Set<String> seen = new HashSet<>();
		Map<Long, String> chosen = new HashMap<>();
		for (AcceptedSuggestion a : accept) {
			if (a == null || a.suggestionId() == null || !seen.add(a.suggestionId())) {
				throw invalid();
			}
			ActionItem item = byId.get(a.suggestionId());
			if (item == null) {
				throw invalid();
			}
			chosen.put(item.id(), content(a.content()));
		}
		return chosen;
	}

	/** 고친 문구: 앞뒤 공백을 지우고 1~200자. 없으면 null(제안 문구 그대로) */
	private String content(String raw) {
		if (raw == null) {
			return null;
		}
		String content = raw.strip();
		int length = content.codePointCount(0, content.length());
		if (length < 1 || length > policies.actionContentMaxLength()) {
			throw invalid();
		}
		return content;
	}

	private static FinishView view(List<ActionItem> rows) {
		return new FinishView(rows.stream()
			.map(r -> new FinishView.SavedAction(r.publicId(), r.content(), r.status()))
			.toList());
	}

	private static BusinessException invalid() {
		return new BusinessException(ErrorCode.VALIDATION_FAILED);
	}

	/** 같은 키로 다시 온 finish가 같은 요청인지 가리는 지문: 세션 공개 ID와 본문의 해시(spec) */
	private String fingerprint(String sessionPublicId, List<AcceptedSuggestion> accept) {
		String body = json.writeValueAsString(accept == null ? List.of() : accept);
		try {
			MessageDigest digest = MessageDigest.getInstance("SHA-256");
			digest.update(String.valueOf(sessionPublicId).getBytes(StandardCharsets.UTF_8));
			digest.update((byte) 0);
			digest.update(body.getBytes(StandardCharsets.UTF_8));
			return HexFormat.of().formatHex(digest.digest());
		}
		catch (NoSuchAlgorithmException e) {
			throw new IllegalStateException(e);
		}
	}

	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

}
