package com.chaekmeokja.book;

import com.chaekmeokja.book.domain.Book;
import java.time.Instant;

/**
 * 다른 모듈과 api에 보여 주는 책 한 권(책 한 권의 모양에서 다른 기능이 채울 칸을 뺀 것).
 *
 * @param author 없으면 {@code null}
 * @param status {@code reading}·{@code finished}
 * @param lastReadAt 아직 읽기 시작하지 않았으면 {@code null}
 * @param coverUrl 표지 주소(https). 책 찾기로 고르지 않은 책은 {@code null}
 * @param publisher 출판사. 책 찾기로 고르거나 책 고치기에서 넣지 않았으면 {@code null}
 */
public record BookSummary(
        String id,
        String title,
        String author,
        String status,
        Instant lastReadAt,
        Instant createdAt,
        String coverUrl,
        String publisher) {

    public static BookSummary from(Book book) {
        return new BookSummary(
                book.publicId(),
                book.title(),
                book.author(),
                book.status().value(),
                book.lastReadAt(),
                book.createdAt(),
                book.coverUrl(),
                book.publisher());
    }
}
