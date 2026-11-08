package com.chaekmeokja.book.api;

import java.time.Instant;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.book.application.ListedBook;

import org.jspecify.annotations.Nullable;

/**
 * 책 한 권의 모양(spec "책 한 권의 모양"). 문장 수를 모르는 응답(추가)은 {@code highlightCount}가 0이다.
 */
record BookResponse(String id, String title, @Nullable String author, String status, int highlightCount, @Nullable Instant lastReadAt,
		Instant createdAt) {

	static BookResponse from(BookSummary book) {
		return of(book, 0);
	}

	static BookResponse from(ListedBook listed) {
		return of(listed.book(), listed.highlightCount());
	}

	private static BookResponse of(BookSummary book, int highlightCount) {
		return new BookResponse(book.id(), book.title(), book.author(), book.status(), highlightCount,
				book.lastReadAt(), book.createdAt());
	}

}
