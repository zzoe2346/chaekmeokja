package com.chaekmeokja.review.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.event.Idempotency;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.NewHighlight;
import com.chaekmeokja.highlight.SavedHighlight;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.review.NewPageSentence;
import com.chaekmeokja.review.ReviewCompleted;
import com.chaekmeokja.review.Reviews;
import com.chaekmeokja.review.domain.ConfirmRules;
import com.chaekmeokja.review.domain.PageSentence;
import com.chaekmeokja.review.domain.PageSentenceRepository;
import com.chaekmeokja.review.domain.PageSheet;
import com.chaekmeokja.review.domain.ReviewDraft;
import com.chaekmeokja.review.domain.ReviewDraftRepository;
import com.chaekmeokja.review.domain.SentenceRange;
import com.chaekmeokja.session.ReviewSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 되짚어 보기. 남의 세션과 없는 세션은 같은 404 NOT_FOUND다.
 * 문장 글은 로그에 남기지 않는다.
 */
@Service
public class ReviewService implements Reviews {

    private static final Pattern UUID_SHAPE =
            Pattern.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

    /** 장부의 엔드포인트 이름 */
    static final String COMPLETE_ENDPOINT = "review-complete";

    /** 분석이 끝난 사진 상태. 이 사진만 마칠 수 있고 {@code progress.ready}로 센다 */
    static final Set<String> ANALYZED = Set.of("ready", "low_ocr", "failed");

    /** 분석 중인 사진 상태. 있으면 앱이 다시 부른다({@code pollAfterMs}) */
    static final Set<String> ANALYZING = Set.of("queued", "processing");

    private final Sessions sessions;

    private final Photos photos;

    private final PageSentenceRepository pageSentences;

    private final UserAccounts userAccounts;

    private final PolicyProperties policies;

    private final ReviewDraftRepository drafts;

    private final DraftCodec codec;

    private final Clock clock;

    private final Highlights highlights;

    private final ApplicationEventPublisher events;

    private final Idempotency idempotency;

    private final JsonMapper json;

    private final TransactionTemplate tx;

    ReviewService(
            Sessions sessions,
            Photos photos,
            PageSentenceRepository pageSentences,
            UserAccounts userAccounts,
            PolicyProperties policies,
            ReviewDraftRepository drafts,
            DraftCodec codec,
            Clock clock,
            Highlights highlights,
            ApplicationEventPublisher events,
            Idempotency idempotency,
            JsonMapper json,
            PlatformTransactionManager transactions) {
        this.idempotency = idempotency;
        this.json = json;
        this.tx = new TransactionTemplate(transactions);
        this.highlights = highlights;
        this.events = events;
        this.sessions = sessions;
        this.photos = photos;
        this.pageSentences = pageSentences;
        this.userAccounts = userAccounts;
        this.policies = policies;
        this.drafts = drafts;
        this.codec = codec;
        this.clock = clock;
    }

    /**
     * 세션의 사진을 {@code shotOrder} 순으로, 표시 묶음·추천과 함께(REV-01·02·03·06). 세션 상태는 따지지 않는다.
     * 만료 세션을 먼저 닫으므로(SES-04) 쓰기 트랜잭션이다.
     *
     * @throws BusinessException 없거나 남의 세션이면 404 NOT_FOUND
     */
    @Transactional
    public ReviewView get(String userPublicId, String sessionPublicId) {
        long userId = userId(userPublicId);
        ReviewSession session = sessions.findForReview(userId, sessionPublicId);
        List<PhotoRef> refs = photos.forSession(session.id());
        Map<Long, PageSheet> sheets = sheets(refs);
        Map<Long, ReviewDraft> saved = refs.isEmpty()
                ? Map.of()
                : drafts.findByImageIdIn(refs.stream().map(PhotoRef::id).toList()).stream()
                        .collect(Collectors.toMap(ReviewDraft::imageId, d -> d));
        List<ReviewView.Photo> items = refs.stream()
                .map(ref -> photo(
                        ref,
                        sheets.get(ref.id()),
                        saved.containsKey(ref.id()) ? codec.view(saved.get(ref.id())) : null))
                .toList();
        int ready =
                (int) refs.stream().filter(r -> ANALYZED.contains(r.status())).count();
        boolean analyzing = refs.stream().anyMatch(r -> ANALYZING.contains(r.status()));
        boolean recommending =
                items.stream().anyMatch(p -> ReviewView.Recommendation.PENDING.equals(p.recommendation()));
        return new ReviewView(
                session.publicId(),
                session.status(),
                new ReviewView.Progress(refs.size(), ready),
                analyzing || recommending ? policies.reviewPollMs() : null,
                items);
    }

    /**
     * 사진 한 장의 선택을 통째로 저장한다(REV-04·05·10·13, CAP-06). 한 트랜잭션에서 세션 행을 잠그고(R1) 검사한 뒤 바꾼다. 같은 내용을
     * 여러 번 보내도 결과가 같다.
     *
     * @param body 요청 본문 그대로
     * 읽는 중({@code open}) 세션도 받는다. 찍은 직후 고르기 시트가 독서를 마치기 전에 부른다.
     * 책 없는 세션(서랍)도 받는다. 스캔은 책을 정하기 전에 문장을 고르고, 문장은 책을 고른 뒤 완료할 때 생긴다.
     *
     * @throws BusinessException 없거나 남의 세션·이 세션의 사진이 아니면 404,
     * 마친 세션이면 409 SESSION_CLOSED, {@code open}·
     * {@code reviewing}이 아니거나 사진이 {@code replaced}면 409 INVALID_STATE, 분석 전이면 409 REVIEW_NOT_READY, 범위가 틀리면 422 INVALID_SELECTION,
     * 그 밖의 칸이 틀리면 422 VALIDATION_FAILED
     */
    @Transactional
    public DraftView saveDraft(String userPublicId, String sessionPublicId, String photoPublicId, JsonNode body) {
        long userId = userId(userPublicId);
        ReviewSession session = sessions.lockForReview(userId, sessionPublicId);
        if (session.reviewCompleted()) {
            throw new BusinessException(ErrorCode.SESSION_CLOSED);
        }
        if (!"reviewing".equals(session.status())) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        PhotoRef photo = photos.find(userId, photoPublicId)
                .filter(p -> p.sessionId() == session.id())
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        if ("replaced".equals(photo.status())) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        if (!ANALYZED.contains(photo.status())) {
            throw new BusinessException(ErrorCode.REVIEW_NOT_READY);
        }
        DraftRequest request = codec.parse(body);
        checkSelections(
                request.selections(), sheets(List.of(photo)).get(photo.id()).sentenceCount());
        Instant now = clock.instant();
        String selections = codec.writeSelections(request.selections());
        String manualTexts = codec.writeTexts(request.manualTexts());
        ReviewDraft draft = drafts.findById(photo.id()).orElse(null);
        if (draft == null) {
            draft = drafts.save(ReviewDraft.of(photo.id(), selections, manualTexts, request.skipped(), now));
        } else {
            draft.replace(selections, manualTexts, request.skipped(), now);
        }
        if (request.pageNumberPresent()) {
            photos.changePageNumber(userId, photoPublicId, request.pageNumber());
        }
        return codec.view(draft);
    }

    /**
     * AI 추천 받기. 사진의 추천 상태가 {@code none}이면 {@code pending}으로 바꾸고 워커 작업({@code rank_photo})을 넣는다. 이미
     * {@code pending}·{@code done}이면 그대로 200(여러 번 눌러도 작업은 하나). 한 트랜잭션에서 세션 행을 잠그고 검사한다.
     *
     * @throws BusinessException 없거나 남의 세션·이 세션의 사진이 아니면 404, 마친 세션이면 409 SESSION_CLOSED, {@code reviewing}이
     * 아니거나 사진이 {@code replaced}·{@code low_ocr}·{@code failed}이거나 문장이 없으면 409 INVALID_STATE, 분석 전이면 409
     * REVIEW_NOT_READY
     */
    @Transactional
    public RecommendationView requestRecommendation(String userPublicId, String sessionPublicId, String photoPublicId) {
        long userId = userId(userPublicId);
        ReviewSession session = sessions.lockForReview(userId, sessionPublicId);
        if (session.reviewCompleted()) {
            throw new BusinessException(ErrorCode.SESSION_CLOSED);
        }
        if (!"open".equals(session.status()) && !"reviewing".equals(session.status())) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        PhotoRef photo = photos.find(userId, photoPublicId)
                .filter(p -> p.sessionId() == session.id())
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        if ("replaced".equals(photo.status())) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        if (!ANALYZED.contains(photo.status())) {
            throw new BusinessException(ErrorCode.REVIEW_NOT_READY);
        }
        String now = recommendation(photo, sheets(List.of(photo)).get(photo.id()));
        if (ReviewView.Recommendation.UNAVAILABLE.equals(now)) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        if (ReviewView.Recommendation.DONE.equals(now)) {
            return new RecommendationView(now);
        }
        return new RecommendationView(photos.requestRecommendation(photo.id()));
    }

    /**
     * 되짚어 보기를 마친다(REV-12, ADR 0013). 한 트랜잭션에서 세션 행을 잠그고, 분석이 끝난 사진마다 문장을 확정·해제로 남긴 뒤
     * 세션을 {@code done}으로 하고 {@code ReviewCompleted}를 낸다. {@code registered} 사진은 막지 않고 확정에서 뺀다(R3).
     * 이미 마친 세션이면 확정한 문장으로 같은 모양의 응답을 다시 만들어 준다(200, ADR 0010 7번).
     *
     * @throws BusinessException 키가 없거나 UUID가 아니면 422 VALIDATION_FAILED, 없거나 남의 세션이면 404, 책 없는 세션(서랍)이면
     * 409 SESSION_NO_BOOK, {@code reviewing}이
     * 아니면 409 INVALID_STATE, 분석 중인 사진이 있으면 409 REVIEW_NOT_READY
     */
    public CompleteView complete(String userPublicId, String sessionPublicId, String idempotencyKey) {
        if (idempotencyKey == null || !UUID_SHAPE.matcher(idempotencyKey).matches()) {
            throw new BusinessException(
                    ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of("Idempotency-Key", "요청마다 UUID 키를 보내 주세요")));
        }
        long userId = userId(userPublicId);
        // 장부(ADR 0010): processing을 먼저 커밋하고, 확정과 같은 트랜잭션에서 done으로 바꾼다. 실패하면(4xx 포함) 줄을 지운다
        Optional<String> replay =
                idempotency.begin(userId, COMPLETE_ENDPOINT, idempotencyKey, fingerprint(sessionPublicId));
        if (replay.isPresent()) {
            return json.readValue(replay.get(), CompleteView.class);
        }
        try {
            return tx.execute(status -> {
                CompleteView view = completeLocked(userId, sessionPublicId);
                idempotency.complete(userId, COMPLETE_ENDPOINT, idempotencyKey, json.writeValueAsString(view));
                return view;
            });
        } catch (RuntimeException e) {
            try {
                idempotency.release(userId, COMPLETE_ENDPOINT, idempotencyKey);
            } catch (RuntimeException releaseFailure) {
                // 원래 응답(404, 409 등)을 가리지 않는다. 남은 processing 줄은 보관 기간이 지나면 덮인다
                e.addSuppressed(releaseFailure);
            }
            throw e;
        }
    }

    /** 책 없는 세션(서랍)에는 문장을 남기지 않는다(문장의 {@code book_id}는 비어 있을 수 없다). 책을 고른 뒤 한다 */
    private static void requireBook(ReviewSession session) {
        if (!session.hasBook()) {
            throw new BusinessException(ErrorCode.SESSION_NO_BOOK);
        }
    }

    /** 완료의 처리 트랜잭션 본문. 부른 쪽 트랜잭션에서 돈다 */
    private CompleteView completeLocked(long userId, String sessionPublicId) {
        ReviewSession session = sessions.lockForReview(userId, sessionPublicId);
        requireBook(session);
        if (session.reviewCompleted()) {
            // 이미 마쳤으면 확정한 문장으로 같은 모양의 응답을 다시 만든다(ADR 0010 7번). 동시에 온 다른 키도 여기로 온다
            return completeView(highlights.forSession(session.id()));
        }
        if (!"reviewing".equals(session.status())) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        List<PhotoRef> refs = photos.forSession(session.id());
        if (refs.stream().anyMatch(r -> ANALYZING.contains(r.status()))) {
            throw new BusinessException(ErrorCode.REVIEW_NOT_READY);
        }
        List<PhotoRef> analyzed =
                refs.stream().filter(r -> ANALYZED.contains(r.status())).toList();
        Map<Long, PageSheet> sheets = sheets(analyzed);
        Map<Long, ReviewDraft> saved = analyzed.isEmpty()
                ? Map.of()
                : drafts.findByImageIdIn(analyzed.stream().map(PhotoRef::id).toList()).stream()
                        .collect(Collectors.toMap(ReviewDraft::imageId, d -> d));
        List<NewHighlight> rows = new ArrayList<>();
        for (PhotoRef photo : analyzed) {
            ReviewDraft draft = saved.get(photo.id());
            ConfirmRules.Choice choice = draft == null
                    ? null
                    : new ConfirmRules.Choice(codec.readSelections(draft), codec.readTexts(draft), draft.skipped());
            for (ConfirmRules.Row row : ConfirmRules.rows(sheets.get(photo.id()), choice)) {
                rows.add(new NewHighlight(
                        userId,
                        session.id(),
                        photo.id(),
                        row.range() == null ? null : row.range().start(),
                        row.range() == null ? null : row.range().end(),
                        row.sentenceCount(),
                        row.text(),
                        row.markType(),
                        row.detectedBy(),
                        row.confirmed() ? "confirmed" : "dismissed"));
            }
        }
        List<SavedHighlight> confirmed = highlights.confirm(rows).stream()
                .filter(SavedHighlight::confirmed)
                .toList();
        sessions.completeReview(session.id());
        events.publishEvent(new ReviewCompleted(
                userId, session.id(), confirmed.stream().map(SavedHighlight::id).toList()));
        return completeView(confirmed);
    }

    private CompleteView completeView(List<SavedHighlight> confirmed) {
        int sentenceCount =
                confirmed.stream().mapToInt(SavedHighlight::sentenceCount).sum();
        return new CompleteView(
                confirmed.size(),
                sentenceCount,
                confirmed.stream().map(SavedHighlight::publicId).toList());
    }

    /** 각 {@code 0 ≤ start ≤ end < sentenceCount}이고 서로 겹치지 않아야 한다. 바로 옆 범위는 합치지 않는다(사용자가 나눈 것) */
    private static void checkSelections(List<SentenceRange> selections, int sentenceCount) {
        List<SentenceRange> sorted = selections.stream()
                .sorted(Comparator.comparingInt(SentenceRange::start))
                .toList();
        for (int i = 0; i < sorted.size(); i++) {
            SentenceRange r = sorted.get(i);
            boolean outside = r.start() < 0 || r.start() > r.end() || r.end() >= sentenceCount;
            boolean overlaps = i > 0 && sorted.get(i - 1).end() >= r.start();
            if (outside || overlaps) {
                throw new BusinessException(ErrorCode.INVALID_SELECTION);
            }
        }
    }

    /**
     * 사진의 페이지 문장 전체를 {@code idx} 순으로, 표시·추천 꼬리표와 함께(REV-14). 분석 전이면 빈 목록.
     *
     * @throws BusinessException 없거나 남의 사진이면 404, 다시 찍기로 바뀌었으면({@code replaced}) 409 INVALID_STATE
     */
    @Transactional(readOnly = true)
    public SentencesView sentences(String userPublicId, String photoPublicId) {
        long userId = userId(userPublicId);
        PhotoRef photo =
                photos.find(userId, photoPublicId).orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        if ("replaced".equals(photo.status())) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        PageSheet sheet = sheets(List.of(photo)).get(photo.id());
        return new SentencesView(sheet.sentences().stream()
                .map(s -> new SentencesView.Sentence(
                        s.idx(), s.rawText(), sheet.isMarked(s.idx()), sheet.isRecommended(s.idx())))
                .toList());
    }

    /** 문장을 보이는 사진({@code ready})의 문장표. 다른 사진은 빈 표 */
    private Map<Long, PageSheet> sheets(List<PhotoRef> refs) {
        List<Long> readyIds = refs.stream()
                .filter(r -> "ready".equals(r.status()))
                .map(PhotoRef::id)
                .toList();
        Map<Long, List<PageSentence>> byImage = readyIds.isEmpty()
                ? Map.of()
                : pageSentences.findByImageIdInOrderByImageIdAscIdxAsc(readyIds).stream()
                        .collect(Collectors.groupingBy(PageSentence::imageId));
        return refs.stream()
                .collect(Collectors.toMap(
                        PhotoRef::id,
                        r -> byImage.containsKey(r.id())
                                ? PageSheet.of(byImage.get(r.id()), policies.reviewRecommendedMax())
                                : PageSheet.empty()));
    }

    private static ReviewView.Photo photo(PhotoRef ref, PageSheet sheet, DraftView draft) {
        List<ReviewView.Marked> marked = sheet.marked().stream()
                .map(g ->
                        new ReviewView.Marked(g.range().start(), g.range().end(), sheet.text(g.range()), g.markType()))
                .toList();
        // 추천은 사용자가 누를 때만 고른다. 끝나기 전에는 문장만 보이고 추천은 비운다
        String recommendation = recommendation(ref, sheet);
        List<ReviewView.Recommended> recommended = !ReviewView.Recommendation.DONE.equals(recommendation)
                ? List.of()
                : sheet.recommended().stream()
                        .map(r -> new ReviewView.Recommended(r.start(), r.end(), sheet.text(r)))
                        .toList();
        int other = sheet.sentenceCount() - sheet.markedSentenceCount() - recommended.size();
        return new ReviewView.Photo(
                ref.publicId(),
                ref.shotOrder(),
                ref.pageNumber(),
                ref.status(),
                sheet.sentenceCount(),
                other,
                marked,
                recommended,
                draft,
                recommendation);
    }

    /**
     * 사진의 AI 추천 상태. 문장을 보이는 사진({@code ready}, 문장 있음)만 받을 수 있다. {@code none}인데 순위가 이미 있으면(이 기능 전
     * 워커가 분석 때 고른 것) {@code done}으로 본다
     */
    private static String recommendation(PhotoRef ref, PageSheet sheet) {
        if (!"ready".equals(ref.status()) || sheet.sentenceCount() == 0) {
            return ReviewView.Recommendation.UNAVAILABLE;
        }
        if (ReviewView.Recommendation.NONE.equals(ref.rankStatus())
                && sheet.sentences().stream().anyMatch(s -> s.llmRank() != null)) {
            return ReviewView.Recommendation.DONE;
        }
        return ref.rankStatus();
    }

    @Override
    @Transactional(readOnly = true)
    public Map<Long, Integer> draftedPhotoCounts(Collection<Long> sessionIds) {
        if (sessionIds.isEmpty()) {
            return Map.of();
        }
        List<PhotoRef> alive = photos.forSessions(sessionIds);
        if (alive.isEmpty()) {
            return Map.of();
        }
        Set<Long> drafted = drafts
                .findByImageIdIn(alive.stream().map(PhotoRef::id).toList())
                .stream()
                .map(ReviewDraft::imageId)
                .collect(Collectors.toSet());
        return alive.stream()
                .filter(p -> drafted.contains(p.id()))
                .collect(Collectors.groupingBy(PhotoRef::sessionId, Collectors.summingInt(p -> 1)));
    }

    @Override
    @Transactional
    public void addSentences(long imageId, List<NewPageSentence> sentences) {
        Instant now = clock.instant();
        for (NewPageSentence s : sentences) {
            pageSentences.insert(
                    imageId,
                    s.idx(),
                    s.text(),
                    s.bboxJson(),
                    s.llmRank(),
                    s.llmPromptVersion(),
                    s.markType(),
                    s.markGroup(),
                    s.markDetectedBy(),
                    now);
        }
    }

    /** 같은 키로 다시 온 완료가 같은 요청인지 가리는 지문: 세션 공개 ID의 해시 */
    private static String fingerprint(String sessionPublicId) {
        try {
            return HexFormat.of()
                    .formatHex(MessageDigest.getInstance("SHA-256")
                            .digest(String.valueOf(sessionPublicId).getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    /** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
    private long userId(String userPublicId) {
        return userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
    }
}
