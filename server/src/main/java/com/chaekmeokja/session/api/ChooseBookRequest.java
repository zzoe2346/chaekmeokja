package com.chaekmeokja.session.api;

/**
 * {@code PATCH /sessions/{sessionId}/book} 본문. 검사는 서비스가 한다.
 *
 * @param bookId 이 세션의 사진이 나온 책(bk_…)
 */
record ChooseBookRequest(String bookId) {
}
