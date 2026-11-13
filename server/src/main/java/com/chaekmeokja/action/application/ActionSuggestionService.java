package com.chaekmeokja.action.application;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashSet;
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
import com.chaekmeokja.common.config.LlmProperties;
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

	private final LlmProperties llm;

	private final PublicIdGenerator ids;

	private final Clock clock;

	private final TransactionTemplate tx;

	/** LLM 호출을 제한 시간과 함께 기다리려고 다른 스레드에서 부른다 */
	private final ExecutorService llmCalls = Executors.newVirtualThreadPerTaskExecutor();

	ActionSuggestionService(Sessions sessions, Highlights highlights, Books books, UserAccounts userAccounts,
			SuggestionStateRepository states, ActionItemRepository items, ActionSuggester suggester,
			PolicyProperties policies, LlmProperties llm, PublicIdGenerator ids, Clock clock, PlatformTransactionManager transactions) {
		this.sessions = sessions;
		this.highlights = highlights;
		this.books = books;
		this.userAccounts = userAccounts;
		this.states = states;
		this.items = items;
		this.suggester = suggester;
		this.policies = policies;
		this.llm = llm;
		this.ids = ids;
		this.clock = clock;
		this.tx = new TransactionTemplate(transactions);
	}

	/**
	 * 이번 세션 문장으로 만든 제안(ACT-01·04·07). 이미 만들었으면 LLM을 부르지 않고 그대로 준다.
	 *
	 * @throws BusinessException 없거나 남의 세션이면 404 NOT_FOUND, 되짚어 보기를 마치지 않았으면 409 INVALID_STATE, 남긴 문장이
	 * 없으면 409 NO_HIGHLIGHTS, 다른 요청이 만드는 중이면 409 SUGGESTION_IN_PROGRESS, 스위치가 꺼졌거나(ACT-08) LLM이 실패하면 503
	 * ACTION_UNAVAILABLE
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
		states.releaseStaleRegenerate(session.id(), staleBefore, now);
		if (!llm.actionSuggestEnabled()) {
			// 스위치가 꺼져 있다(ACT-08): 선점하지 않고, 이미 만든 제안만 준다. 만들 차례면 상한을 쓰지 않고 503
			SuggestionState state = state(session.id());
			if (claimable(state, staleBefore)) {
				log.info("action suggestion disabled session={}", session.id());
				throw new BusinessException(ErrorCode.ACTION_UNAVAILABLE);
			}
			return new Prepared(answer(state, session.bookId()), null);
		}
		if (states.claimFirst(session.id(), now, staleBefore, policies.actionLlmCallsMax()) == 1) {
			return new Prepared(null, Claim.first(userId, session, state(session.id()).attempt(), input(confirmed),
					policies.maxActionSuggestions()));
		}
		// 선점하지 못했다: 다른 요청이 만드는 중이거나, 이미 만들었거나, 호출 상한에 닿았다
		SuggestionState state = state(session.id());
		if (claimable(state, staleBefore) && state.llmCallsUsed() >= policies.actionLlmCallsMax()) {
			log.warn("action suggestion call cap session={} calls={}", session.id(), state.llmCallsUsed());
			throw new BusinessException(ErrorCode.ACTION_UNAVAILABLE);
		}
		return new Prepared(answer(state, session.bookId()), null);
	}

	/** 새로 만들 차례인지: 아직 없거나, 만들던 요청이 오래 멈췄다 */
	private static boolean claimable(SuggestionState state, Instant staleBefore) {
		return SuggestionState.NONE.equals(state.status())
				|| (SuggestionState.GENERATING.equals(state.status()) && state.generatingStartedAt() != null
						&& !state.generatingStartedAt().isAfter(staleBefore));
	}

	/**
	 * 남긴 것 말고 다시 제안받는다(ACT-02, P-ACT-02). 남기지 않은 제안은 {@code replaced}가 되고 빈 자리에 새 제안이 들어간다.
	 *
	 * @param keepIds 남길 제안(ac_…). 지금 {@code proposed}인 이 세션의 제안이어야 한다
	 * @throws BusinessException 세션 검사는 {@link #suggest}와 같다. 만드는 중이면 409 SUGGESTION_IN_PROGRESS, 제안이 없거나 마쳤으면
	 * 409 INVALID_STATE, 다 썼으면 409 REGENERATE_LIMIT, {@code keepIds}가 어긋나면 422 VALIDATION_FAILED, 스위치 꺼짐·호출
	 * 상한·LLM 실패면 503 ACTION_UNAVAILABLE
	 */
	public SuggestionsView regenerate(String userPublicId, String sessionPublicId, List<String> keepIds) {
		long userId = userId(userPublicId);
		Claim claim = tx.execute(status -> prepareRegenerate(userId, sessionPublicId, keepIds));
		return generate(claim);
	}

	/** 트랜잭션 A(다시 제안): spec의 검사 순서대로 보고 선점한다 */
	private Claim prepareRegenerate(long userId, String sessionPublicId, List<String> keepIds) {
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
		states.releaseStaleRegenerate(session.id(), now.minus(policies.actionGeneratingStaleAfter()), now);
		// finish와 같이 상태 행을 잠가 읽는다. 잠그지 않으면 그사이 finish가 커밋해 남길 제안이 todo가 되고,
		// 상태(409 INVALID_STATE)보다 keepIds 검사(422)가 먼저 걸린다(V33)
		SuggestionState state = states.lockBySessionId(session.id())
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
		checkRegenerable(state);
		List<ActionItem> proposed = items.findBySessionIdAndStatusOrderBySlotAsc(session.id(), ActionItem.PROPOSED);
		List<ActionItem> kept = kept(proposed, keepIds);
		if (!llm.actionSuggestEnabled()) {
			// 스위치가 꺼져 있다(ACT-08): 검사를 모두 통과해도 LLM을 부르지 않는다. 제안 행과 횟수는 그대로
			log.info("action suggestion disabled session={}", session.id());
			throw new BusinessException(ErrorCode.ACTION_UNAVAILABLE);
		}
		if (state.llmCallsUsed() >= policies.actionLlmCallsMax()) {
			log.warn("action suggestion call cap session={} calls={}", session.id(), state.llmCallsUsed());
			throw new BusinessException(ErrorCode.ACTION_UNAVAILABLE);
		}
		if (states.claimRegenerate(session.id(), now, policies.maxRegenerations(), policies.actionLlmCallsMax()) == 0) {
			// 그사이 다른 요청이 선점했다
			checkRegenerable(state(session.id()));
			throw new BusinessException(ErrorCode.SUGGESTION_IN_PROGRESS);
		}
		List<Integer> keptSlots = kept.stream().map(ActionItem::slot).toList();
		List<Integer> freeSlots = new ArrayList<>();
		for (int slot = 1; slot <= policies.maxActionSuggestions(); slot++) {
			if (!keptSlots.contains(slot)) {
				freeSlots.add(slot);
			}
		}
		return new Claim(userId, session.id(), session.bookId(), state(session.id()).attempt(), input(confirmed),
				true, kept.stream().map(ActionItem::id).toList(), kept.stream().map(ActionItem::content).toList(),
				freeSlots.size(), freeSlots, SuggestionState.GENERATED);
	}

	/** 다시 제안할 수 있는 상태인지(검사 2·3) */
	private void checkRegenerable(SuggestionState state) {
		switch (state.status()) {
			case SuggestionState.GENERATING -> throw new BusinessException(ErrorCode.SUGGESTION_IN_PROGRESS);
			case SuggestionState.GENERATED -> {
			}
			default -> throw new BusinessException(ErrorCode.INVALID_STATE);
		}
		if (state.regenerationsUsed() >= policies.maxRegenerations()) {
			throw new BusinessException(ErrorCode.REGENERATE_LIMIT);
		}
	}

	/** 검사 4: 남길 제안은 지금 {@code proposed}이고 서로 다르며, 바꿀 제안이 하나는 남아야 한다 */
	private static List<ActionItem> kept(List<ActionItem> proposed, List<String> keepIds) {
		if (keepIds == null || keepIds.stream().anyMatch(id -> id == null)
				|| new HashSet<>(keepIds).size() != keepIds.size()) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED);
		}
		Map<String, ActionItem> byId = proposed.stream().collect(Collectors.toMap(ActionItem::publicId, i -> i));
		List<ActionItem> kept = new ArrayList<>();
		for (String id : keepIds) {
			ActionItem item = byId.get(id);
			if (item == null) {
				throw new BusinessException(ErrorCode.VALIDATION_FAILED);
			}
			kept.add(item);
		}
		if (kept.size() >= proposed.size()) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED);
		}
		return kept;
	}

	private List<HighlightText> input(List<HighlightText> confirmed) {
		return confirmed.stream().limit(policies.actionSourceInputMax()).toList();
	}

	/** LLM을 부르고(트랜잭션 밖) 검증해 저장한다. 실패하면 상태를 되돌리고 503 */
	private SuggestionsView generate(Claim claim) {
		SuggestionRequest request = new SuggestionRequest(claim.input().stream().map(HighlightText::text).toList(),
				claim.keptContents(), claim.count());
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

	/**
	 * 트랜잭션 B: 내 시도 번호가 아직 {@code generating}일 때만 제안을 쓴다. 늦었으면 지금 상태로 답한다. 다시 제안이면 남기지 않은
	 * 제안을 {@code replaced}로 바꾼 뒤 빈 자리에 넣는다.
	 */
	private SuggestionsView save(Claim claim, List<Valid> valid) {
		Instant now = clock.instant();
		int marked = claim.regenerate() ? states.markRegenerated(claim.sessionId(), claim.attempt(), now)
				: states.markGenerated(claim.sessionId(), claim.attempt(), now);
		if (marked == 0) {
			log.info("action suggestion late session={} attempt={}", claim.sessionId(), claim.attempt());
			return answer(state(claim.sessionId()), claim.bookId());
		}
		if (claim.regenerate()) {
			List<Long> keep = new ArrayList<>(claim.keepIds());
			keep.add(-1L);
			items.replaceProposedExcept(claim.sessionId(), keep, now);
		}
		for (int i = 0; i < valid.size(); i++) {
			Valid v = valid.get(i);
			List<Long> sourceIds = v.positions().stream().map(p -> claim.input().get(p).id()).toList();
			items.save(ActionItem.propose(ids.generate(IdPrefix.ACTION), claim.userId(), claim.sessionId(),
					claim.bookId(), claim.freeSlots().get(i), v.content(), sourceIds, now));
		}
		items.flush();
		return proposedView(state(claim.sessionId()), claim.bookId());
	}

	/** 실패: 내 시도 번호일 때만 되돌린다(첫 제안은 {@code none}, 다시 제안은 {@code generated}). 다시 제안 횟수는 줄지 않는다(D16) */
	private BusinessException fail(Claim claim) {
		BusinessException unavailable = new BusinessException(ErrorCode.ACTION_UNAVAILABLE);
		revert(claim, unavailable);
		return unavailable;
	}

	/** 내 시도 번호일 때만 되돌린다. 되돌리기마저 실패하면 원래 오류에 붙여 두고 원래 응답을 지킨다 */
	private void revert(Claim claim, RuntimeException cause) {
		try {
			tx.executeWithoutResult(status -> states.revert(claim.sessionId(), claim.attempt(), claim.back(),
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
			case SuggestionState.FINISHED -> finishedView(state, bookId);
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

	/** 마친 세션(ACT-07): 저장한 것과 넘긴 것, 제안마다 {@code result}. 지운 것은 뺀다 */
	private SuggestionsView finishedView(SuggestionState state, long bookId) {
		List<ActionItem> rows = items.findBySessionIdAndStatusInAndDeletedAtIsNullOrderBySlotAsc(state.sessionId(),
				List.of(ActionItem.TODO, ActionItem.DONE, ActionItem.DISMISSED));
		return new SuggestionsView("finished", suggestions(rows, bookId, ActionItem::status),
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
			.map(r -> SuggestionsView.Source.of(r, bookTitle))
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

	/**
	 * 선점한 요청이 LLM을 부를 때 필요한 값.
	 *
	 * @param keepIds 다시 제안에서 남긴 제안의 내부 ID
	 * @param keptContents LLM에 겹치지 말라고 줄 남긴 제안 문구
	 * @param count LLM에 요청할 제안 수
	 * @param freeSlots 새 제안을 넣을 자리, 차례대로
	 * @param back 실패하면 되돌릴 상태
	 */
	private record Claim(long userId, long sessionId, long bookId, int attempt, List<HighlightText> input,
			boolean regenerate, List<Long> keepIds, List<String> keptContents, int count, List<Integer> freeSlots,
			String back) {

		static Claim first(long userId, ReviewedSession session, int attempt, List<HighlightText> input, int count) {
			List<Integer> slots = new ArrayList<>();
			for (int slot = 1; slot <= count; slot++) {
				slots.add(slot);
			}
			return new Claim(userId, session.id(), session.bookId(), attempt, input, false, List.of(), List.of(), count,
					slots, SuggestionState.NONE);
		}

	}

	/** 트랜잭션 A의 결과: 바로 줄 응답이거나 선점 */
	private record Prepared(SuggestionsView ready, Claim claim) {
	}

}
