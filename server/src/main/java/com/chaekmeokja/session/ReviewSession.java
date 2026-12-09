package com.chaekmeokja.session;

/**
 * 되짚어 보기가 보는 세션(review의 조회·임시 저장·완료). 다른 모듈은 세션을 내부 ID로 가리킨다.
 *
 * @param id 세션의 내부 ID(사진 행의 {@code session_id})
 * @param publicId 세션의 공개 ID(se_…)
 * @param status {@code open}·{@code reviewing}·{@code done}
 * @param reviewCompleted 되짚어 보기를 마쳤는지({@code review_completed_at} 있음). 사진 없이 끝난 {@code done}은 {@code false}
 * @param hasBook 책을 골랐는지. 책 없는 세션(서랍)은 문장을 남길 수 없다(409 SESSION_NO_BOOK)
 */
public record ReviewSession(long id, String publicId, String status, boolean reviewCompleted, boolean hasBook) {
}
