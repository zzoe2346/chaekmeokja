package com.chaekmeokja.library.application;

import java.time.Instant;

/**
 * 서재의 오늘의 복습(RVW-04).
 *
 * @param reviewId rv_…
 * @param highlightId hl_…
 * @param text 보일 글, 자르지 않는다
 * @param bookTitle 책 제목
 * @param page 쪽수, 없으면 {@code null}
 * @param savedAt 문장을 남긴 시각
 */
public record TodayReviewLine(
        String reviewId, String highlightId, String text, String bookTitle, Integer page, Instant savedAt) {}
