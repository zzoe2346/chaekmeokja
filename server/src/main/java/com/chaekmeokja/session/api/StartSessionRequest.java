package com.chaekmeokja.session.api;

/**
 * {@code POST /sessions} 본문. 검사는 서비스가 한다.
 *
 * @param bookId 읽을 책(bk_…)
 */
record StartSessionRequest(String bookId) {
}
