package com.chaekmeokja.book.application;

import java.time.Instant;

import com.chaekmeokja.book.domain.Book;

/**
 * 책 한 권(api가 응답으로 옮겨 담는다).
 *
 * @param author 없으면 {@code null}
 * @param status {@code reading}·{@code finished}
 * @param lastReadAt 아직 읽기 시작하지 않았으면 {@code null}
 */
public record BookView(String id, String title, String author, String status, Instant lastReadAt,
		Instant createdAt) {

	static BookView from(Book book) {
		return new BookView(book.publicId(), book.title(), book.author(), book.status().value(), book.lastReadAt(),
				book.createdAt());
	}

}
