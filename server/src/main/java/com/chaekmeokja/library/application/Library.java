package com.chaekmeokja.library.application;

import java.util.List;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.session.OpenSession;

/**
 * 서재 홈에 모은 값.
 *
 * @param openSession 열린 세션, 없으면 {@code null}
 * @param pending 되짚어 보기를 기다리는 세션, 끝난 시각 최근 순으로 최대 {@code library-pending-limit}개
 * @param pendingTotal 되짚어 보기를 기다리는 세션 전체 수
 * @param readingBooks 읽는 책, 최대 {@code library-reading-books-limit}권
 * @param readingBookTotal 읽는 책 전체 수. 넘으면 앱이 {@code GET /books?status=reading}으로 모두 보여 준다
 */
public record Library(OpenSession openSession, List<PendingReview> pending, long pendingTotal, List<BookSummary> readingBooks, long readingBookTotal, long finishedBookCount) {
}
