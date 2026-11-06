package com.chaekmeokja.library.application;

import java.time.Instant;

/**
 * 서재 홈의 정리할 독서 한 줄 중 되짚어 보기({@code type: review}, REV-13).
 *
 * @param sessionId 세션의 공개 ID(se_…)
 * @param remainingPhotoCount 사진 수 − 임시 저장이 있는 살아 있는 사진 수
 */
public record PendingReview(String sessionId, String bookTitle, int photoCount, int remainingPhotoCount, Instant endedAt)
		implements PendingLine {
}
