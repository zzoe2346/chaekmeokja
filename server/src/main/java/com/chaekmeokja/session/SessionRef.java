package com.chaekmeokja.session;

/**
 * 다른 모듈이 세션을 가리키는 값. 표에는 내부 ID를, API에는 공개 ID를 쓴다.
 *
 * @param id 내부 ID(다른 모듈 표의 {@code session_id})
 * @param publicId 밖으로 내보내는 ID(se_…)
 */
public record SessionRef(long id, String publicId) {
}
