package com.chaekmeokja.book.application;

import com.chaekmeokja.common.config.BookSearchProperties;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import java.text.Normalizer;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

/**
 * 책 찾기({@code GET /books/search}). 서버의 카카오 키로 제목을 찾아 고를 책을 돌려준다. 저장하지 않는다.
 * 로그에는 검색어를 남기지 않고 결과 수와 실패 종류만 남긴다.
 */
@Service
public class BookSearchService {

    private static final Logger log = LoggerFactory.getLogger(BookSearchService.class);

    private final BookCatalog catalog;

    private final BookSearchLimiter limiter;

    private final BookSearchProperties properties;

    private final PolicyProperties policies;

    BookSearchService(
            BookCatalog catalog,
            BookSearchLimiter limiter,
            BookSearchProperties properties,
            PolicyProperties policies) {
        this.catalog = catalog;
        this.limiter = limiter;
        this.properties = properties;
        this.policies = policies;
    }

    /**
     * @throws BusinessException 검색어가 비었거나 길면 422 VALIDATION_FAILED, 키가 없거나 카카오가 실패·시간 초과하면 503
     * BOOK_SEARCH_UNAVAILABLE, 1분 한도를 넘으면 429 RATE_LIMITED
     */
    public List<FoundBook> search(String userPublicId, String query) {
        String q = query == null ? "" : query.strip();
        if (q.isEmpty()) {
            throw invalid("검색어를 입력해 주세요");
        }
        int max = policies.bookSearchQueryMaxLength();
        String nfc = Normalizer.normalize(q, Normalizer.Form.NFC);
        if (nfc.codePointCount(0, nfc.length()) > max) {
            throw invalid("검색어는 " + max + "자까지 쓸 수 있어요");
        }
        if (!properties.enabled()) {
            throw new BusinessException(ErrorCode.BOOK_SEARCH_UNAVAILABLE);
        }
        limiter.acquire(userPublicId);
        long started = System.nanoTime();
        try {
            List<FoundBook> found = catalog.search(q, policies.bookSearchResultLimit()).stream()
                    .map(this::fitted)
                    .toList();
            log.info("book search ok=true count={} latencyMs={}", found.size(), elapsedMillis(started));
            return found;
        } catch (RuntimeException e) {
            log.warn(
                    "book search ok=false latencyMs={} error={}",
                    elapsedMillis(started),
                    e.getClass().getSimpleName());
            throw new BusinessException(ErrorCode.BOOK_SEARCH_UNAVAILABLE);
        }
    }

    /**
     * 고른 책을 그대로 {@code POST /books}에 보내도 422가 나지 않게, 받지 않을 선택 칸(https가 아닌 표지, 긴 ISBN·출판사·표지 주소)은
     * 비운다. 카카오 응답을 그대로 믿지 않는다
     */
    private FoundBook fitted(FoundBook book) {
        String cover = book.coverUrl() != null
                        && book.coverUrl().length() <= policies.bookCoverUrlMaxLength()
                        && BookText.isHttpsUrl(book.coverUrl())
                ? book.coverUrl()
                : null;
        String isbn = fits(book.isbn(), policies.bookIsbnMaxLength());
        String publisher = fits(book.publisher(), policies.bookPublisherMaxLength());
        return new FoundBook(book.title(), book.authors(), publisher, isbn, cover);
    }

    private static String fits(String value, int maxLength) {
        return value != null && value.codePointCount(0, value.length()) <= maxLength ? value : null;
    }

    private static BusinessException invalid(String message) {
        return new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of("query", message)));
    }

    private static long elapsedMillis(long started) {
        return (System.nanoTime() - started) / 1_000_000;
    }
}
