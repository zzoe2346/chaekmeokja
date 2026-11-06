package com.chaekmeokja.reminder;

/**
 * 오늘의 복습 한 행.
 *
 * @param reviewPublicId rv_…
 * @param highlightId 오늘 문장의 내부 ID. 글과 쪽은 부르는 쪽이 highlight에서 읽는다
 */
public record TodayReview(String reviewPublicId, long highlightId) {
}
