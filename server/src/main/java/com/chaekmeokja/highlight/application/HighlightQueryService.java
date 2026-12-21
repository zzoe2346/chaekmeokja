package com.chaekmeokja.highlight.application;

import com.chaekmeokja.book.BookName;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.pagination.Cursor;
import com.chaekmeokja.common.pagination.CursorPage;
import com.chaekmeokja.common.pagination.LikePattern;
import com.chaekmeokja.common.pagination.PageRequest;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightFeelings;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.user.UserAccounts;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 내 문장 목록과 검색(MY-01·02). 다루는 것은 그 사용자의 {@code confirmed}이고 지우지 않은 문장뿐이다.
 */
@Service
public class HighlightQueryService {

    /** 검색어에 맞는 책이 없을 때 {@code IN}에 넣는 없는 ID(빈 목록은 SQL이 되지 않는다) */
    private static final List<Long> NO_BOOK = List.of(-1L);

    private final HighlightRepository highlights;

    private final Books books;

    private final Photos photos;

    private final UserAccounts userAccounts;

    private final PolicyProperties policies;

    private final HighlightFeelings feelings;

    HighlightQueryService(
            HighlightRepository highlights,
            Books books,
            Photos photos,
            UserAccounts userAccounts,
            PolicyProperties policies,
            HighlightFeelings feelings) {
        this.feelings = feelings;
        this.highlights = highlights;
        this.books = books;
        this.photos = photos;
        this.userAccounts = userAccounts;
        this.policies = policies;
    }

    /**
     * 목록 한 쪽.
     *
     * @param bookPublicId 이 책만, 없으면 모두
     * @param q 검색어. 앞뒤 공백을 지우고 비면 거르지 않는다
     * @throws BusinessException 남의 책·없는 책은 404, {@code q}가 너무 길면 422 VALIDATION_FAILED
     */
    @Transactional(readOnly = true)
    public CursorPage<HighlightItem> list(String userPublicId, String bookPublicId, String q, PageRequest page) {
        String query = checkedQuery(q);
        long userId = userId(userPublicId);
        Long bookId =
                bookPublicId == null ? null : books.find(userId, bookPublicId).id();
        String pattern = query == null ? null : LikePattern.contains(query);
        List<Long> patternBookIds = NO_BOOK;
        if (query != null) {
            List<Long> matching = books.idsMatching(userId, query);
            patternBookIds = matching.isEmpty() ? NO_BOOK : matching;
        }
        Cursor cursor = page.cursor();
        List<Highlight> fetched = highlights.findPage(
                userId,
                bookId,
                pattern,
                patternBookIds,
                cursor == null ? null : time(cursor),
                cursor == null ? null : cursor.id(),
                page.fetchSize());
        CursorPage<Highlight> rows =
                CursorPage.of(fetched, page, h -> new Cursor(h.createdAt().toString(), h.publicId()));
        List<HighlightItem> items = items(rows.items());
        return new CursorPage<>(items, rows.nextCursor());
    }

    /** 상세(MY-03). @throws BusinessException 남의 것·없는 것·dismissed·지운 것은 모두 404 */
    @Transactional(readOnly = true)
    public HighlightDetail detail(String userPublicId, String highlightPublicId) {
        long userId = userId(userPublicId);
        Highlight h = target(userId, highlightPublicId);
        return detail(userId, h);
    }

    /** 찾은 문장의 상세. 같은 트랜잭션에서 고친 뒤 응답에도 쓴다 */
    HighlightDetail detail(long userId, Highlight h) {
        HighlightItem item = items(List.of(h)).getFirst();
        String photoId = photos.forSession(h.sessionId()).stream()
                .filter(p -> p.id() == h.imageId())
                .map(PhotoRef::publicId)
                .findFirst()
                .orElse(null);
        String originalText = Highlight.MANUAL.equals(h.markType()) ? null : h.text();
        return HighlightDetail.of(item, originalText, h.editMethod(), photoId, feeling(h.id()));
    }

    /** 저장한 감상. 없으면 {@code null} */
    private HighlightFeeling feeling(long highlightId) {
        return feelings.find(highlightId)
                .map(r -> new HighlightFeeling(r.rating(), emotions(r.emotions()), r.memo(), r.updatedAt()))
                .orElse(null);
    }

    /**
     * 연관 있는 문장(MY-04, P-MY-01). 대상의 임베딩이 없으면 빈 목록.
     *
     * @throws BusinessException 남의 것·없는 것·dismissed·지운 것은 404
     */
    @Transactional(readOnly = true)
    public List<SimilarHighlight> similar(String userPublicId, String highlightPublicId) {
        long userId = userId(userPublicId);
        Highlight target = target(userId, highlightPublicId);
        List<HighlightRepository.SimilarRow> found =
                highlights.findSimilar(target.id(), policies.similarMinScore(), policies.similarMax());
        if (found.isEmpty()) {
            return List.of();
        }
        Map<Long, Highlight> rows =
                highlights
                        .findAllById(found.stream()
                                .map(HighlightRepository.SimilarRow::getId)
                                .toList())
                        .stream()
                        .collect(Collectors.toMap(Highlight::id, h -> h));
        // 두 조회 사이에 하드 삭제된 행(책 삭제)은 거른다
        List<HighlightRepository.SimilarRow> kept =
                found.stream().filter(r -> rows.containsKey(r.getId())).toList();
        List<HighlightItem> items =
                items(kept.stream().map(r -> rows.get(r.getId())).toList());
        List<SimilarHighlight> result = new ArrayList<>();
        for (int i = 0; i < items.size(); i++) {
            result.add(SimilarHighlight.of(items.get(i), kept.get(i).getScore().doubleValue()));
        }
        return result;
    }

    /** 내 문장 API의 대상. @throws BusinessException 없으면 404 */
    Highlight target(long userId, String highlightPublicId) {
        return highlights
                .findTarget(highlightPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
    }

    /** 책 이름표, 쪽수, 감상 요약을 붙인다. 감상은 쪽마다 한 번 더 읽는다(기본 키 조회) */
    List<HighlightItem> items(List<Highlight> rows) {
        Map<Long, BookName> names =
                books.names(rows.stream().map(Highlight::bookId).distinct().toList());
        Map<Long, Integer> pages =
                pages(rows.stream().map(Highlight::sessionId).distinct().toList());
        Map<Long, HighlightFeelings.Row> found =
                feelings.findAll(rows.stream().map(Highlight::id).toList());
        return rows.stream()
                .map(h -> item(h, names.get(h.bookId()), pages.get(h.imageId()), found.get(h.id())))
                .toList();
    }

    private static HighlightItem.FeelingBrief brief(HighlightFeelings.Row row) {
        if (row == null) {
            return null;
        }
        return new HighlightItem.FeelingBrief(row.rating(), emotions(row.emotions()));
    }

    /** 저장할 때 검사한 키만 있다. 코드에서 키를 뺐다면 옛 행의 그 키는 보이지 않는다 */
    private static List<FeelingEmotion> emotions(List<String> keys) {
        return keys.stream().map(FeelingEmotion::of).flatMap(Optional::stream).toList();
    }

    private Map<Long, Integer> pages(Collection<Long> sessionIds) {
        if (sessionIds.isEmpty()) {
            return Map.of();
        }
        return photos.forSessions(sessionIds).stream()
                .filter(p -> p.pageNumber() != null)
                .collect(Collectors.toMap(PhotoRef::id, PhotoRef::pageNumber));
    }

    private static HighlightItem item(Highlight h, BookName book, Integer page, HighlightFeelings.Row feeling) {
        HighlightItem.BookLabel label =
                book == null ? null : new HighlightItem.BookLabel(book.publicId(), book.title());
        return new HighlightItem(
                h.publicId(),
                h.shownText(),
                h.sentenceCount(),
                label,
                page,
                h.markType(),
                h.createdAt(),
                brief(feeling),
                note(feeling));
    }

    /** 한 줄 감상. 감상이 없거나 감상 글이 비었으면 null */
    private static String note(HighlightFeelings.Row row) {
        if (row == null || row.memo() == null || row.memo().isBlank()) {
            return null;
        }
        return row.memo();
    }

    private String checkedQuery(String q) {
        if (q == null) {
            return null;
        }
        String query = q.strip();
        if (query.isEmpty()) {
            return null;
        }
        int max = policies.highlightSearchMaxLength();
        if (query.codePointCount(0, query.length()) > max) {
            throw new BusinessException(
                    ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of("q", "검색어는 " + max + "자까지예요")));
        }
        return query;
    }

    private static Instant time(Cursor cursor) {
        try {
            return Instant.parse(cursor.value());
        } catch (DateTimeParseException e) {
            throw Cursor.invalid();
        }
    }

    long userId(String userPublicId) {
        return userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
    }
}
