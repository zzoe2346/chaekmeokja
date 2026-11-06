package com.chaekmeokja.library.api;

import java.time.Instant;
import java.util.List;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.library.application.Library;
import com.chaekmeokja.library.application.PendingLine;
import com.chaekmeokja.library.application.PendingReview;
import com.chaekmeokja.library.application.PendingSuggestion;
import com.chaekmeokja.session.OpenSession;
import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * {@code GET /library}(spec "GET /library"). {@code pending}은 되짚어 보기 줄(REV-13)과 해보기 줄(ACT-07)을 섞는다. {@code todayReview}·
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

	/**
	 * 정리할 독서 한 줄. {@code review} 줄은 사진 수({@code docs/work/2026-11-05-review-look-back/spec.md}), {@code action} 줄은
	 * 제안 수({@code docs/work/2026-11-05-action-suggest/spec.md})를 갖는다. 그 줄에 없는 칸은 내보내지 않는다.
	 */
	@JsonInclude(JsonInclude.Include.NON_NULL)
	record PendingItem(String type, String sessionId, String bookTitle, Integer photoCount, Integer remainingPhotoCount,
			Integer suggestionCount, Instant endedAt) {

		static PendingItem from(PendingLine line) {
			return switch (line) {
				case PendingReview review -> new PendingItem("review", review.sessionId(), review.bookTitle(),
						review.photoCount(), review.remainingPhotoCount(), null, review.endedAt());
				case PendingSuggestion suggestion -> new PendingItem("action", suggestion.sessionId(),
						suggestion.bookTitle(), null, null, suggestion.suggestionCount(), suggestion.endedAt());
			};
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
