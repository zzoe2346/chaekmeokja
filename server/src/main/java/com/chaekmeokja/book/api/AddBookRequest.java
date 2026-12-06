package com.chaekmeokja.book.api;

/**
 * {@code POST /books} 본문. 검사(앞뒤 공백, 길이)는 서비스가 한다.
 *
 * @param author 선택. 없거나 빈 문자열이면 저자 없음
 * @param isbn 선택. 책 찾기({@code GET /books/search})로 고른 책의 ISBN
 * @param publisher 선택. 책 찾기로 고른 책의 출판사
 * @param coverUrl 선택. 책 찾기로 고른 책의 표지 주소. 절대 https 주소만 받는다
 */
record AddBookRequest(String title, String author, String isbn, String publisher, String coverUrl) {
}
