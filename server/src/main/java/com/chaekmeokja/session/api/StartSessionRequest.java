package com.chaekmeokja.session.api;

/**
 * {@code POST /sessions} 본문. 검사는 서비스가 한다.
 *
 * @param bookId 읽을 책(bk_…). 보내지 않으면 책 없는 세션(서랍, 스캔의 "나중에 고르기")
 */
record StartSessionRequest(String bookId) {
}
