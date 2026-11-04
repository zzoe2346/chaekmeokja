package com.chaekmeokja.session.api;

/**
 * {@code POST /sessions/{sessionId}/end} 본문. 본문을 보내지 않아도 된다.
 *
 * @param endedAt 선택. 앱이 독서 끝을 누른 시각(ISO-8601). 형식 검사는 서비스가 한다
 */
record EndSessionRequest(String endedAt) {
}
