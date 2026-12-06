package com.chaekmeokja.library.api;

import java.time.Instant;
import java.util.List;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.library.application.BookDetail;
import com.chaekmeokja.session.EndedSession;

import com.fasterxml.jackson.annotation.JsonInclude;

import org.jspecify.annotations.Nullable;

/**
 * {@code GET /books/{bookId}}(LIB-04): 책 한 권의 모양 + {@code sessions}, {@code sessionTotal}, {@code actionCount}.
 * {@code highlightCount}는 highlight가, {@code actionCount}는 action이 센다. {@code coverUrl}·{@code publisher}는 있을 때만 내보낸다.
 */
record BookDetailResponse(String id, String title, @Nullable String author, String status, int highlightCount,
		@Nullable Instant lastReadAt, Instant createdAt, List<SessionItem> sessions, long sessionTotal, int actionCount,
		@JsonInclude(JsonInclude.Include.NON_NULL) @Nullable String coverUrl,
		@JsonInclude(JsonInclude.Include.NON_NULL) @Nullable String publisher) {

	static BookDetailResponse from(BookDetail detail) {
		BookSummary book = detail.book();
		return new BookDetailResponse(book.id(), book.title(), book.author(), book.status(), detail.highlightCount(),
				book.lastReadAt(), book.createdAt(),
				detail.sessions()
					.stream()
					.map(s -> SessionItem.from(s, detail.sessionHighlightCounts().getOrDefault(s.id(), 0)))
					.toList(),
				detail.sessionTotal(), detail.actionCount(), book.coverUrl(), book.publisher());
	}

	/** 끝난 세션 한 줄. 날짜는 앱이 {@code startedAt}을 사용자 시간대로 바꿔 보인다. {@code highlightCount}는 그 세션의 문장 수 */
	record SessionItem(String id, Instant startedAt, Instant endedAt, long readSeconds, int highlightCount) {

		static SessionItem from(EndedSession session, int highlightCount) {
			return new SessionItem(session.id(), session.startedAt(), session.endedAt(), session.readSeconds(),
					highlightCount);
		}

	}

}
