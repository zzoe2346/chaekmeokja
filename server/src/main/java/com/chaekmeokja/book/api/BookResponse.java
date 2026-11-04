package com.chaekmeokja.book.api;

import java.time.Instant;

import com.chaekmeokja.book.application.BookView;

/**
 * 책 한 권의 모양(spec "책 한 권의 모양"). {@code highlightCount}는 highlights가 채울 때까지 0이다.
 */
record BookResponse(String id, String title, String author, String status, int highlightCount, Instant lastReadAt,
		Instant createdAt) {

	static BookResponse from(BookView book) {
		return new BookResponse(book.id(), book.title(), book.author(), book.status(), 0, book.lastReadAt(),
				book.createdAt());
	}

}
