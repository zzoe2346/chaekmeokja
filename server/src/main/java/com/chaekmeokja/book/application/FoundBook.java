package com.chaekmeokja.book.application;

import java.util.List;

/**
 * 책 찾기 결과 한 권. 빈 문자열은 {@code null}로 바꾼 값이다.
 *
 * @param authors 없으면 빈 목록
 * @param publisher 없으면 {@code null}
 * @param isbn ISBN13, 없으면 ISBN10, 둘 다 없으면 {@code null}
 * @param coverUrl 절대 https 주소, 없으면 {@code null}
 */
public record FoundBook(String title, List<String> authors, String publisher, String isbn, String coverUrl) {
}
