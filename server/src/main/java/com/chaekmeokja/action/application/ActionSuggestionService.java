package com.chaekmeokja.action.application;

import java.time.Clock;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.function.Function;
import java.util.stream.Collectors;

import com.chaekmeokja.action.application.SuggestionRules.Valid;
import com.chaekmeokja.action.domain.ActionItem;
import com.chaekmeokja.action.domain.ActionItemRepository;
import com.chaekmeokja.action.domain.SuggestionState;
import com.chaekmeokja.action.domain.SuggestionStateRepository;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.highlight.HighlightRef;
import com.chaekmeokja.highlight.HighlightText;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.session.ReviewedSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 해보기 제안 받기(docs/work/2026-11-05-action-suggest/spec.md, ADR 0014). 선점(트랜잭션 A) → LLM(트랜잭션 밖) → 저장(트랜잭션 B,
 * 시도 번호 확인). 남의 세션과 없는 세션은 같은 404 NOT_FOUND다. 문장 글과 제안 글은 로그에 남기지 않는다.
 */
@Service
public class ActionSuggestionService implements DisposableBean {

	private static final Logger log = LoggerFactory.getLogger(ActionSuggestionService.class);

	private final Sessions sessions;

	private final Highlights highlights;

	private final Books books;

	private final UserAccounts userAccounts;

	private final SuggestionStateRepository states;

	private final ActionItemRepository items;

	private final ActionSuggester suggester;

	private final PolicyProperties policies;

	private final PublicIdGenerator ids;

	private final Clock clock;

	private final TransactionTemplate tx;

	/** LLM 호출을 제한 시간과 함께 기다리려고 다른 스레드에서 부른다 */
	private final ExecutorService llmCalls = Executors.newVirtualThreadPerTaskExecutor();

	ActionSuggestionService(Sessions sessions, Highlights highlights, Books books, UserAccounts userAccounts,
			SuggestionStateRepository states, ActionItemRepository items, ActionSuggester suggester,
			PolicyProperties policies, PublicIdGenerator ids, Clock clock, PlatformTransactionManager transactions) {
		this.sessions = sessions;
		this.highlights = highlights;
		this.books = books;
		this.userAccounts = userAccounts;
		this.states = states;
		this.items = items;
		this.suggester = suggester;
		this.policies = policies;
		this.ids = ids;
		this.clock = clock;
		this.tx = new TransactionTemplate(transactions);
	}

	/**
	 * 이번 세션 문장으로 만든 제안(ACT-01·04·07). 이미 만들었으면 LLM을 부르지 않고 그대로 준다.
	 *
	 * @throws BusinessException 없거나 남의 세션이면 404 NOT_FOUND, 되짚어 보기를 마치지 않았으면 409 INVALID_STATE, 남긴 문장이
	 * 없으면 409 NO_HIGHLIGHTS, 다른 요청이 만드는 중이면 409 SUGGESTION_IN_PROGRESS, LLM이 실패하면 503 ACTION_UNAVAILABLE
	 */
	public SuggestionsView suggest(String userPublicId, String sessionPublicId) {
		long userId = userId(userPublicId);
		Prepared prepared = tx.execute(status -> prepare(userId, sessionPublicId));
		if (prepared.ready() != null) {
			return prepared.ready();
		}
		return generate(prepared.claim());
	}

	/** 트랜잭션 A: 세션·문장 검사, 상태 행 넣기, 선점. 이미 있으면 바로 줄 응답 */
	private Prepared prepare(long userId, String sessionPublicId) {
		ReviewedSession session = sessions.reviewed(userId, sessionPublicId);
		if (!session.reviewCompleted()) {
			throw new BusinessException(ErrorCode.INVALID_STATE);
		}
		List<HighlightText> confirmed = highlights.confirmedOf(session.id());
		if (confirmed.isEmpty()) {
			throw new BusinessException(ErrorCode.NO_HIGHLIGHTS);
		}
		Instant now = clock.instant();
		states.insertIfAbsent(session.id(), userId, now);
		Instant staleBefore = now.minus(policies.actionGeneratingStaleAfter());
		if (states.claimFirst(session.id(), now, staleBefore, policies.actionLlmCallsMax()) == 1) {
			List<HighlightText> input = confirmed.stream().limit(policies.actionSourceInputMax()).toList();
			return new Prepared(null, new Claim(userId, session.id(), session.bookId(), state(session.id()).attempt(), input));
		}
		// 선점하지 못했다: 다른 요청이 만드는 중이거나, 이미 만들었거나, 호출 상한에 닿았다
		SuggestionState state = state(session.id());
		boolean claimable = SuggestionState.NONE.equals(state.status())
				|| (SuggestionState.GENERATING.equals(state.status()) && state.generatingStartedAt() != null
						&& !state.generatingStartedAt().isAfter(staleBefore));
		if (claimable && state.llmCallsUsed() >= policies.actionLlmCallsMax()) {
			log.warn("action suggestion call cap session={} calls={}", session.id(), state.llmCallsUsed());
			throw new BusinessException(ErrorCode.ACTION_UNAVAILABLE);
		}
		return new Prepared(answer(state, session.bookId()), null);
	}

	/** LLM을 부르고(트랜잭션 밖) 검증해 저장한다. 실패하면 상태를 되돌리고 503 */
	private SuggestionsView generate(Claim claim) {
		SuggestionRequest request = new SuggestionRequest(claim.input().stream().map(HighlightText::text).toList(),
				List.of(), policies.maxActionSuggestions());
		long started = System.nanoTime();
		List<Valid> valid;
		try {
			valid = SuggestionRules.validate(call(request), request.sentences().size(), request.count(),
					policies.actionContentMaxLength());
		}
		catch (RuntimeException e) {
			log.warn("action suggestion failed session={} attempt={} latencyMs={} reason={}", claim.sessionId(),
					claim.attempt(), elapsedMs(started), e.getClass().getSimpleName());
			throw fail(claim);
		}
		if (valid.isEmpty()) {
			log.warn("action suggestion failed session={} attempt={} latencyMs={} reason=no-valid-suggestion",
					claim.sessionId(), claim.attempt(), elapsedMs(started));
			throw fail(claim);
		}
		log.info("action suggestion ok session={} attempt={} latencyMs={} count={}", claim.sessionId(), claim.attempt(),
				elapsedMs(started), valid.size());
		try {
			return tx.execute(status -> save(claim, valid));
		}
		catch (RuntimeException e) {
			// 저장이 롤백되면 generating이 남아 다음 요청이 모두 409가 된다. 내 시도면 none으로 되돌리고 원래 오류를 낸다
			log.warn("action suggestion save failed session={} attempt={} reason={}", claim.sessionId(), claim.attempt(),
					e.getClass().getSimpleName());
			revert(claim, e);
			throw e;
		}
	}

	/** 트랜잭션 B: 내 시도 번호가 아직 {@code generating}일 때만 제안을 쓴다. 늦었으면 지금 상태로 답한다 */
	private SuggestionsView save(Claim claim, List<Valid> valid) {
		Instant now = clock.instant();
		if (states.markGenerated(claim.sessionId(), claim.attempt(), now) == 0) {
			log.info("action suggestion late session={} attempt={}", claim.sessionId(), claim.attempt());
			return answer(state(claim.sessionId()), claim.bookId());
		}
		int slot = 1;
		for (Valid v : valid) {
			List<Long> sourceIds = v.positions().stream().map(p -> claim.input().get(p).id()).toList();
			items.save(ActionItem.propose(ids.generate(IdPrefix.ACTION), claim.userId(), claim.sessionId(),
					claim.bookId(), slot++, v.content(), sourceIds, now));
		}
		items.flush();
		return proposedView(state(claim.sessionId()), claim.bookId());
	}

	/** 실패: 내 시도 번호일 때만 {@code none}으로 되돌린다. 다시 제안 횟수는 줄지 않는다(D16) */
	private BusinessException fail(Claim claim) {
		BusinessException unavailable = new BusinessException(ErrorCode.ACTION_UNAVAILABLE);
		revert(claim, unavailable);
		return unavailable;
	}

	/** 내 시도 번호일 때만 {@code none}으로. 되돌리기마저 실패하면 원래 오류에 붙여 두고 원래 응답을 지킨다 */
	private void revert(Claim claim, RuntimeException cause) {
		try {
			tx.executeWithoutResult(status -> states.revert(claim.sessionId(), claim.attempt(), SuggestionState.NONE,
					clock.instant()));
		}
		catch (RuntimeException e) {
			log.warn("action suggestion revert failed session={} attempt={} reason={}", claim.sessionId(),
					claim.attempt(), e.getClass().getSimpleName());
			cause.addSuppressed(e);
		}
	}

	/** 선점하지 못한 요청의 응답(spec 상태 표) */
	private SuggestionsView answer(SuggestionState state, long bookId) {
		return switch (state.status()) {
			case SuggestionState.GENERATED -> proposedView(state, bookId);
			case SuggestionState.GENERATING -> throw new BusinessException(ErrorCode.SUGGESTION_IN_PROGRESS);
			// 그사이 다른 요청이 실패해 none으로 되돌렸다. 앱은 잠시 뒤 다시 부른다
			case SuggestionState.NONE -> throw new BusinessException(ErrorCode.SUGGESTION_IN_PROGRESS);
			default -> throw new BusinessException(ErrorCode.INVALID_STATE);
		};
	}

	private SuggestionsView proposedView(SuggestionState state, long bookId) {
		List<ActionItem> proposed = items.findBySessionIdAndStatusOrderBySlotAsc(state.sessionId(), ActionItem.PROPOSED);
		return new SuggestionsView("proposed", suggestions(proposed, bookId, item -> null),
				policies.maxRegenerations() - state.regenerationsUsed());
	}

	/** 제안마다 근거 문장(근거 순서)과 책 제목·쪽수 */
	private List<SuggestionsView.Suggestion> suggestions(List<ActionItem> rows, long bookId,
			Function<ActionItem, String> result) {
		Map<Long, HighlightRef> refs = highlights
			.refs(rows.stream().flatMap(r -> r.sourceHighlightIds().stream()).distinct().toList())
			.stream()
			.collect(Collectors.toMap(HighlightRef::id, r -> r));
		String bookTitle = books.titles(List.of(bookId)).get(bookId);
		return rows.stream()
			.map(r -> new SuggestionsView.Suggestion(r.publicId(), r.content(),
					sources(r.sourceHighlightIds(), refs, bookTitle), result.apply(r)))
			.toList();
	}

	private static List<SuggestionsView.Source> sources(Collection<Long> sourceIds, Map<Long, HighlightRef> refs,
			String bookTitle) {
		return sourceIds.stream()
			.map(refs::get)
			.filter(r -> r != null)
			.map(r -> new SuggestionsView.Source(r.publicId(), r.text(), bookTitle, r.page()))
			.toList();
	}

	/** 제한 시간({@code action-llm-timeout}) 안에 LLM 답을 받는다. 넘으면 호출을 끊고 실패로 본다 */
	private List<SuggestedAction> call(SuggestionRequest request) {
		Future<List<SuggestedAction>> future = llmCalls.submit(() -> suggester.suggest(request));
		try {
			return future.get(policies.actionLlmTimeout().toMillis(), TimeUnit.MILLISECONDS);
		}
		catch (TimeoutException e) {
			future.cancel(true);
			throw new IllegalStateException("LLM 제한 시간 초과", e);
		}
		catch (ExecutionException e) {
			throw new IllegalStateException("LLM 호출 실패", e.getCause());
		}
		catch (InterruptedException e) {
			future.cancel(true);
			Thread.currentThread().interrupt();
			throw new IllegalStateException("LLM 호출이 끊겼다", e);
		}
	}

	private SuggestionState state(long sessionId) {
		return states.findById(sessionId).orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

	private static long elapsedMs(long startedNanos) {
		return TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - startedNanos);
	}

	@Override
	public void destroy() {
		llmCalls.shutdownNow();
	}

	/** 선점한 요청이 LLM을 부를 때 필요한 값 */
	private record Claim(long userId, long sessionId, long bookId, int attempt, List<HighlightText> input) {
	}

	/** 트랜잭션 A의 결과: 바로 줄 응답이거나 선점 */
	private record Prepared(SuggestionsView ready, Claim claim) {
	}

}
