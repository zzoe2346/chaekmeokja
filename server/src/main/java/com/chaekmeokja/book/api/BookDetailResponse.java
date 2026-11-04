package com.chaekmeokja.book.api;

import java.time.Instant;
import java.util.List;

import com.chaekmeokja.book.application.BookView;

/**
 * {@code GET /books/{bookId}}(LIB-04): 책 한 권의 모양 + {@code sessions}, {@code actionCount}.
 * 두 칸은 session-capture·action이 채울 때까지 비어 있다(키는 있다).
 */
record BookDetailResponse(String id, String title, String author, String status, int highlightCount,
		Instant lastReadAt, Instant createdAt, List<Object> sessions, int actionCount) {

	static BookDetailResponse from(BookView book) {
		return new BookDetailResponse(book.id(), book.title(), book.author(), book.status(), 0, book.lastReadAt(),
				book.createdAt(), List.of(), 0);
	}

}
