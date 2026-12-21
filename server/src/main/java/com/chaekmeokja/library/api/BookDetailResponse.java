package com.chaekmeokja.library.api;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.library.application.BookDetail;
import com.chaekmeokja.session.EndedSession;
import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * {@code GET /books/{bookId}}(LIB-04): 책 한 권의 모양 + {@code sessions}, {@code sessionTotal}.
 * {@code highlightCount}는 highlight가 센다. {@code actionCount}는 늘 0이다(아래 {@link #from}). {@code coverUrl}·{@code publisher}는 있을 때만 내보낸다.
 */
record BookDetailResponse(
        String id,
        String title,
        @Nullable String author,
        String status,
        int highlightCount,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable Integer actionCount,
        @Nullable Instant lastReadAt,
        Instant createdAt,
        List<SessionItem> sessions,
        long sessionTotal,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable String coverUrl,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable String publisher) {

    /**
     * {@code actionCount}는 해보기를 뺀 뒤에도 2.2.0 이하 앱이 꼭 있어야 하는 칸으로 읽어서 0으로 둔다(없으면 책 상세를 못 연다).
     * 최소 지원 버전을 2.3.0 이상으로 올리면 지운다.
     */
    static BookDetailResponse from(BookDetail detail) {
        BookSummary book = detail.book();
        return new BookDetailResponse(
                book.id(),
                book.title(),
                book.author(),
                book.status(),
                detail.highlightCount(),
                0,
                book.lastReadAt(),
                book.createdAt(),
                detail.sessions().stream()
                        .map(s -> SessionItem.from(
                                s, detail.sessionHighlightCounts().getOrDefault(s.id(), 0)))
                        .toList(),
                detail.sessionTotal(),
                book.coverUrl(),
                book.publisher());
    }

    /** 끝난 세션 한 줄. 날짜는 앱이 {@code startedAt}을 사용자 시간대로 바꿔 보인다. {@code highlightCount}는 그 세션의 문장 수 */
    record SessionItem(String id, Instant startedAt, Instant endedAt, long readSeconds, int highlightCount) {

        static SessionItem from(EndedSession session, int highlightCount) {
            return new SessionItem(
                    session.id(), session.startedAt(), session.endedAt(), session.readSeconds(), highlightCount);
        }
    }
}
