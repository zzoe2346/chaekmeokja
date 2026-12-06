package com.chaekmeokja.book.application;

/**
 * 더할 책({@code POST /books} 본문). 검사는 {@link BookService#add}가 한다.
 *
 * @param author 선택
 * @param isbn 선택. 책 찾기로 고른 책
 * @param publisher 선택. 책 찾기로 고른 책
 * @param coverUrl 선택. 책 찾기로 고른 책의 표지(https)
 */
public record NewBook(String title, String author, String isbn, String publisher, String coverUrl) {
}
