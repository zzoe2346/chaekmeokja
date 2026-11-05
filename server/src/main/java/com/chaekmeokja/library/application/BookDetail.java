package com.chaekmeokja.library.application;

import java.util.List;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.session.EndedSession;

/**
 * 책 상세에 모은 값({@code GET·PATCH /books/{bookId}}, LIB-04).
 *
 * @param sessions 끝난 세션, 최근 순으로 최대 {@code book-detail-sessions-limit}개
 * @param sessionTotal 끝난 세션 전체 수
 */
public record BookDetail(BookSummary book, List<EndedSession> sessions, long sessionTotal) {
}
