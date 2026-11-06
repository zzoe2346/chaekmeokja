package com.chaekmeokja.session;

/**
 * 해보기 제안·완료 요약이 보는 세션(action). 다른 모듈은 세션을 내부 ID로 가리킨다.
 *
 * @param id 세션의 내부 ID
 * @param bookId 세션의 책 내부 ID
 * @param status {@code open}·{@code reviewing}·{@code done}
 * @param reviewCompleted 되짚어 보기를 마쳤는지({@code review_completed_at} 있음)
 * @param readSeconds 읽은 시간(초). 열린 세션은 {@code null}
 * @param photoCount 세션의 사진 수
 */
public record ReviewedSession(long id, String publicId, long bookId, String status, boolean reviewCompleted,
		Long readSeconds, int photoCount) {
}
