package com.chaekmeokja.library.application;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.session.OpenSession;
import java.util.List;
import java.util.Map;

/**
 * 서재 홈에 모은 값.
 *
 * @param openSession 열린 세션, 없으면 {@code null}
 * @param pending 되짚어 보기를 기다리는 세션, 끝난 시각 최근 순으로 최대 {@code library-pending-limit}개
 * @param pendingTotal 되짚어 보기를 기다리는 세션 전체 수
 * @param readingBooks 읽는 책, 최대 {@code library-reading-books-limit}권
 * @param readingBookTotal 읽는 책 전체 수. 넘으면 앱이 {@code GET /books?status=reading}으로 모두 보여 준다
 * @param recentHighlights 최근에 남긴 문장, 최대 {@code library-recent-highlights-limit}개
 * @param highlightCounts 읽는 책의 공개 ID별 문장 수. 없는 책은 0
 * @param todayReview 오늘의 복습 문장(RVW-04), 없으면 {@code null}
 */
public record Library(
        OpenSession openSession,
        List<PendingReview> pending,
        long pendingTotal,
        List<BookSummary> readingBooks,
        long readingBookTotal,
        long finishedBookCount,
        List<RecentHighlightLine> recentHighlights,
        Map<String, Integer> highlightCounts,
        TodayReviewLine todayReview) {}
