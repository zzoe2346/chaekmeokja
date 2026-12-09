package com.chaekmeokja.session.api;

/**
 * {@code POST /sessions} 본문. 검사는 서비스가 한다.
 *
 * @param bookId 읽을 책(bk_…). 보내지 않으면 책 없는 세션(서랍, 스캔의 "나중에 고르기")
 * @param scan 스캔(사진만 찍기)에서 만든 세션인지. 보내지 않으면 {@code false}. {@code bookId}가 없으면 늘 스캔 세션이다
 */
record StartSessionRequest(String bookId, Boolean scan) {
}
