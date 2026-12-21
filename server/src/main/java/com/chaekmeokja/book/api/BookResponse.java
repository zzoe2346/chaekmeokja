package com.chaekmeokja.book.api;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.book.application.ListedBook;
import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;
import org.jspecify.annotations.Nullable;

/**
 * 책 한 권의 모양. 문장 수를 모르는 응답(추가)은 {@code highlightCount}가 0이다. {@code coverUrl}은 책 찾기로 고른 책에만 있고,
 * 없으면 칸을 내보내지 않는다(칸을 더하기 전의 응답을 읽는 앱이 깨지지 않게 필수로 두지 않는다).
 */
record BookResponse(
        String id,
        String title,
        @Nullable String author,
        String status,
        int highlightCount,
        @Nullable Instant lastReadAt,
        Instant createdAt,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable String coverUrl) {

    static BookResponse from(BookSummary book) {
        return of(book, 0);
    }

    static BookResponse from(ListedBook listed) {
        return of(listed.book(), listed.highlightCount());
    }

    private static BookResponse of(BookSummary book, int highlightCount) {
        return new BookResponse(
                book.id(),
                book.title(),
                book.author(),
                book.status(),
                highlightCount,
                book.lastReadAt(),
                book.createdAt(),
                book.coverUrl());
    }
}
