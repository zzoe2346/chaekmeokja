package com.chaekmeokja.library.api;

import java.time.Instant;
import java.util.List;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.library.application.Library;
import com.chaekmeokja.library.application.PendingReview;
import com.chaekmeokja.session.OpenSession;

/**
 * {@code GET /library}(spec "GET /library"). {@code pending}은 되짚어 보기 줄만 채운다(REV-13). {@code todayReview}·
 * {@code recentHighlights}는 그 기능이 채울 때까지 비어 있다(키는 있어 나중에 모양이 바뀌지 않는다).
 */
record LibraryResponse(OpenSessionItem openSession, List<PendingItem> pending, long pendingTotal, List<ReadingBook> readingBooks,
		long readingBookTotal, long finishedBookCount, Object todayReview, List<Object> recentHighlights) {

	static LibraryResponse from(Library library) {
		return new LibraryResponse(OpenSessionItem.from(library.openSession()),
				library.pending().stream().map(PendingItem::from).toList(), library.pendingTotal(), library.readingBooks().stream().map(ReadingBook::from).toList(),
				library.readingBookTotal(), library.finishedBookCount(), null, List.of());
	}

	/** 열린 세션({@code docs/work/2026-11-05-session-reading/spec.md} "GET /library의 openSession"). 없으면 {@code null} */
	record OpenSessionItem(String id, String bookId, Instant startedAt, int photoCount) {

		static OpenSessionItem from(OpenSession session) {
			return session == null ? null
					: new OpenSessionItem(session.id(), session.bookId(), session.startedAt(), session.photoCount());
		}

	}

	/** 정리할 독서 한 줄({@code docs/work/2026-11-05-review-look-back/spec.md} "GET /library의 pending") */
	record PendingItem(String type, String sessionId, String bookTitle, int photoCount, int remainingPhotoCount,
			Instant endedAt) {

		static PendingItem from(PendingReview review) {
			return new PendingItem("review", review.sessionId(), review.bookTitle(), review.photoCount(),
					review.remainingPhotoCount(), review.endedAt());
		}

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
