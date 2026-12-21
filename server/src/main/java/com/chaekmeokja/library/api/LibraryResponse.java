package com.chaekmeokja.library.api;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.library.application.Library;
import com.chaekmeokja.library.application.PendingReview;
import com.chaekmeokja.library.application.RecentHighlightLine;
import com.chaekmeokja.library.application.TodayReviewLine;
import com.chaekmeokja.session.OpenSession;
import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * {@code GET /library}. {@code pending}은 되짚어 보기 줄(REV-13)이다. {@code todayReview}는
 * reminder가, {@code recentHighlights}는 highlight가 채운다.
 */
record LibraryResponse(
        @Nullable OpenSessionItem openSession,
        List<PendingItem> pending,
        long pendingTotal,
        List<ReadingBook> readingBooks,
        long readingBookTotal,
        long finishedBookCount,
        @Nullable TodayReviewItem todayReview,
        List<RecentHighlight> recentHighlights) {

    static LibraryResponse from(Library library) {
        return new LibraryResponse(
                OpenSessionItem.from(library.openSession()),
                library.pending().stream().map(PendingItem::from).toList(),
                library.pendingTotal(),
                library.readingBooks().stream()
                        .map(b -> ReadingBook.from(b, library.highlightCounts().getOrDefault(b.id(), 0)))
                        .toList(),
                library.readingBookTotal(),
                library.finishedBookCount(),
                TodayReviewItem.from(library.todayReview()),
                library.recentHighlights().stream().map(RecentHighlight::from).toList());
    }

    /** 오늘의 복습(RVW-04). 없으면 {@code null} */
    record TodayReviewItem(String reviewId, ReviewHighlightItem highlight) {

        static TodayReviewItem from(TodayReviewLine line) {
            return line == null
                    ? null
                    : new TodayReviewItem(
                            line.reviewId(),
                            new ReviewHighlightItem(
                                    line.highlightId(), line.text(), line.bookTitle(), line.page(), line.savedAt()));
        }
    }

    /** 오늘의 복습 문장. {@code text}는 보일 글이고 자르지 않는다 */
    record ReviewHighlightItem(
            String id,
            String text,
            String bookTitle,
            @Nullable Integer page,
            Instant savedAt) {}

    /** 최근에 남긴 문장 한 줄(LIB-01). 어느 책 몇 쪽인지 함께 준다 */
    record RecentHighlight(
            String id,
            String text,
            String bookTitle,
            @Nullable Integer page) {

        static RecentHighlight from(RecentHighlightLine line) {
            return new RecentHighlight(line.highlightId(), line.text(), line.bookTitle(), line.page());
        }
    }

    /** 열린 세션. 없으면 {@code null} */
    record OpenSessionItem(String id, String bookId, Instant startedAt, int photoCount) {

        static OpenSessionItem from(OpenSession session) {
            return session == null
                    ? null
                    : new OpenSessionItem(session.id(), session.bookId(), session.startedAt(), session.photoCount());
        }
    }

    /** 정리할 독서 한 줄({@code type: review}). 사진 수를 갖는다 */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    record PendingItem(
            String type,
            String sessionId,
            String bookTitle,
            @Nullable Integer photoCount,
            @Nullable Integer remainingPhotoCount,
            Instant endedAt) {

        static PendingItem from(PendingReview review) {
            return new PendingItem(
                    "review",
                    review.sessionId(),
                    review.bookTitle(),
                    review.photoCount(),
                    review.remainingPhotoCount(),
                    review.endedAt());
        }
    }

    /** 책 한 권의 모양({@code GET /books}의 항목과 같다). {@code coverUrl}은 있을 때만 내보낸다 */
    record ReadingBook(
            String id,
            String title,
            @Nullable String author,
            String status,
            int highlightCount,
            @Nullable Instant lastReadAt,
            Instant createdAt,

            @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable
            String coverUrl) {

        static ReadingBook from(BookSummary book, int highlightCount) {
            return new ReadingBook(
                    book.id(),
                    book.title(),
                    book.author(),
                    book.status(),
                    highlightCount,
                    book.lastReadAt(),
                    book.createdAt(),
                    book.coverUrl());
        }
    }
}
