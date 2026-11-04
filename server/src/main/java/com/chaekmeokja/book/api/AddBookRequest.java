package com.chaekmeokja.book.api;

/**
 * {@code POST /books} 본문. 검사(앞뒤 공백, 길이)는 서비스가 한다.
 *
 * @param author 선택. 없거나 빈 문자열이면 저자 없음
 */
record AddBookRequest(String title, String author) {
}
