package com.chaekmeokja.highlight.application;

import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.highlight.HighlightStamp;
import com.chaekmeokja.highlight.HighlightText;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.HighlightsConfirmed;
import com.chaekmeokja.highlight.NewHighlight;
import com.chaekmeokja.highlight.RecentHighlight;
import com.chaekmeokja.highlight.ReviewCandidate;
import com.chaekmeokja.highlight.ReviewHighlight;
import com.chaekmeokja.highlight.SavedHighlight;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.session.Sessions;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 내 문장 만들기와 읽기. 다른 모듈에는 {@link Highlights}로 보인다. 목록·검색 API는 {@link HighlightQueryService}가 맡는다.
 */
@Service
public class HighlightService implements Highlights {

    private static final String CONFIRMED = "confirmed";

    private final HighlightRepository highlights;

    private final PublicIdGenerator ids;

    private final Clock clock;

    private final Photos photos;

    private final Sessions sessions;

    private final ApplicationEventPublisher events;

    HighlightService(
            HighlightRepository highlights,
            PublicIdGenerator ids,
            Clock clock,
            Photos photos,
            Sessions sessions,
            ApplicationEventPublisher events) {
        this.events = events;
        this.photos = photos;
        this.sessions = sessions;
        this.highlights = highlights;
        this.ids = ids;
        this.clock = clock;
    }

    @Override
    @Transactional
    public List<SavedHighlight> confirm(List<NewHighlight> rows) {
        Instant now = clock.instant();
        Map<Long, Long> bookIds = new HashMap<>();
        List<SavedHighlight> saved = rows.stream()
                .map(r -> highlights.save(Highlight.create(
                        ids.generate(IdPrefix.HIGHLIGHT),
                        r.userId(),
                        r.sessionId(),
                        r.imageId(),
                        bookIds.computeIfAbsent(r.sessionId(), sessions::bookIdOf),
                        r.start(),
                        r.end(),
                        r.sentenceCount(),
                        r.text(),
                        r.markType(),
                        r.detectedBy(),
                        r.reviewStatus(),
                        now)))
                .map(HighlightService::saved)
                .toList();
        publishConfirmed(rows, saved);
        return saved;
    }

    /** 세션마다 확정한 문장으로 {@link HighlightsConfirmed}를 낸다(MY-04 임베딩 작업). 확정한 것이 없으면 내지 않는다 */
    private void publishConfirmed(List<NewHighlight> rows, List<SavedHighlight> saved) {
        Map<Long, List<Long>> bySession = new LinkedHashMap<>();
        Map<Long, Long> users = new HashMap<>();
        for (int i = 0; i < rows.size(); i++) {
            if (saved.get(i).confirmed()) {
                bySession
                        .computeIfAbsent(rows.get(i).sessionId(), k -> new ArrayList<>())
                        .add(saved.get(i).id());
                users.put(rows.get(i).sessionId(), rows.get(i).userId());
            }
        }
        bySession.forEach((sessionId, ids) ->
                events.publishEvent(new HighlightsConfirmed(users.get(sessionId), sessionId, List.copyOf(ids))));
    }

    @Override
    @Transactional(readOnly = true)
    public List<SavedHighlight> forSession(long sessionId) {
        return highlights.findBySessionIdAndReviewStatusOrderByIdAsc(sessionId, CONFIRMED).stream()
                .map(HighlightService::saved)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<HighlightText> confirmedOf(long sessionId) {
        return highlights.findBySessionIdAndReviewStatusAndDeletedAtIsNullOrderByIdAsc(sessionId, CONFIRMED).stream()
                .map(h -> new HighlightText(h.id(), h.publicId(), h.shownText()))
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<Long> firstConfirmedSessionId(long userId) {
        return highlights
                .findFirstByUserIdAndReviewStatusOrderByIdAsc(userId, CONFIRMED)
                .map(Highlight::sessionId);
    }

    private static SavedHighlight saved(Highlight h) {
        return new SavedHighlight(h.id(), h.publicId(), h.sentenceCount(), CONFIRMED.equals(h.reviewStatus()));
    }

    @Override
    @Transactional(readOnly = true)
    public List<RecentHighlight> recent(long userId, int limit) {
        List<Highlight> rows = highlights.findByUserIdAndReviewStatusAndDeletedAtIsNullOrderByCreatedAtDescIdDesc(
                userId, CONFIRMED, Limit.of(limit));
        Map<Long, Integer> pages = pagesOf(rows);
        return rows.stream()
                .map(h -> new RecentHighlight(h.id(), h.publicId(), h.shownText(), h.bookId(), pages.get(h.imageId())))
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public Map<Long, Integer> countByBook(long userId, Collection<Long> bookIds) {
        return bookIds.isEmpty() ? Map.of() : counts(highlights.countByBookIds(userId, bookIds));
    }

    @Override
    @Transactional(readOnly = true)
    public Map<Long, Integer> countBySession(long userId, Collection<Long> sessionIds) {
        return sessionIds.isEmpty() ? Map.of() : counts(highlights.countBySessionIds(userId, sessionIds));
    }

    @Override
    @Transactional(readOnly = true)
    public List<HighlightStamp> stamps(long userId, Instant from, Instant to) {
        return highlights.stamps(userId, from, to).stream()
                .map(s -> new HighlightStamp(s.getBookId(), s.getCreatedAt(), s.getRating()))
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<ReviewCandidate> reviewCandidates(long userId, Instant createdBefore) {
        return highlights.reviewCandidates(userId, createdBefore).stream()
                .map(c -> new ReviewCandidate(c.getId(), c.getCreatedAt()))
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<ReviewHighlight> forReview(long userId, Collection<Long> highlightIds) {
        if (highlightIds.isEmpty()) {
            return List.of();
        }
        List<Highlight> rows = highlights.findAllById(highlightIds).stream()
                .filter(h -> h.userId() == userId)
                .toList();
        Map<Long, Integer> pages = pagesOf(rows);
        return rows.stream()
                .map(h -> new ReviewHighlight(
                        h.id(),
                        h.publicId(),
                        h.shownText(),
                        h.bookId(),
                        pages.get(h.imageId()),
                        h.createdAt(),
                        CONFIRMED.equals(h.reviewStatus()) && !h.deleted()))
                .toList();
    }

    /** 사진 내부 ID별 쪽수. 쪽수가 없는 사진은 빠진다 */
    private Map<Long, Integer> pagesOf(List<Highlight> rows) {
        return photos
                .forSessions(rows.stream().map(Highlight::sessionId).distinct().toList())
                .stream()
                .filter(p -> p.pageNumber() != null)
                .collect(Collectors.toMap(PhotoRef::id, PhotoRef::pageNumber));
    }

    /** 내부 ID별 수를 맵으로 */
    static Map<Long, Integer> counts(List<HighlightRepository.IdCount> rows) {
        return rows.stream()
                .collect(Collectors.toMap(
                        HighlightRepository.IdCount::getKey, r -> r.getN().intValue()));
    }
}
