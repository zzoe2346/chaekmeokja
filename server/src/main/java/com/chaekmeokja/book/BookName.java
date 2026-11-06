package com.chaekmeokja.book;

/**
 * 다른 모듈이 문장·해보기 옆에 보이는 책 이름표.
 *
 * @param publicId bk_…
 * @param title 책 제목
 */
public record BookName(String publicId, String title) {
}
