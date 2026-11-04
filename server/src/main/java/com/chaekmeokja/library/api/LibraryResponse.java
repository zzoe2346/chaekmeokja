package com.chaekmeokja.library.api;

import java.time.Instant;
import java.util.List;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.library.application.Library;

/**
 * {@code GET /library}(spec "GET /library"). {@code openSession}·{@code pending}·{@code pendingTotal}·{@code todayReview}·
 * {@code recentHighlights}는 그 기능이 채울 때까지 비어 있다(키는 있어 나중에 모양이 바뀌지 않는다).
 */
record LibraryResponse(Object openSession, List<Object> pending, int pendingTotal, List<ReadingBook> readingBooks,
		long readingBookTotal, long finishedBookCount, Object todayReview, List<Object> recentHighlights) {

	static LibraryResponse from(Library library) {
		return new LibraryResponse(null, List.of(), 0, library.readingBooks().stream().map(ReadingBook::from).toList(),
				library.readingBookTotal(), library.finishedBookCount(), null, List.of());
	}

	/** 책 한 권의 모양({@code GET /books}의 항목과 같다). {@code highlightCount}는 highlights가 채울 때까지 0 */
	record ReadingBook(String id, String title, String author, String status, int highlightCount, Instant lastReadAt,
			Instant createdAt) {

		static ReadingBook from(BookSummary book) {
			return new ReadingBook(book.id(), book.title(), book.author(), book.status(), 0, book.lastReadAt(),
					book.createdAt());
		}

	}

}
