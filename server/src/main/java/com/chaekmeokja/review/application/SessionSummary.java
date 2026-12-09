package com.chaekmeokja.review.application;

/**
 * 오늘의 독서 요약(ACT-05·06).
 *
 * @param readSeconds 세션의 읽은 시간(초)
 * @param photoCount 세션의 사진 수
 * @param savedCount 이 세션의 {@code confirmed} 문장 수, 지운 것 빼고
 * @param askNotification 처음 문장을 남긴 세션이고 아직 알림 시간을 묻지 않았으면 {@code true}
 * @param scan 스캔(사진만 찍기) 세션인지. 앱이 결산에서 읽은 시간 칸을 뺀다
 */
public record SessionSummary(Long readSeconds, int photoCount, int savedCount, boolean askNotification,
		boolean scan) {
}
