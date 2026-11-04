package com.chaekmeokja.book.application;

/**
 * {@code PATCH /books/{bookId}}로 바꿀 칸. 보내지 않은 칸은 그대로 둔다.
 *
 * @param titleSent 제목을 보냈나. 보낸 {@code null}은 422다
 * @param authorSent 저자를 보냈나. 보낸 {@code null}·빈 문자열은 저자를 지운다
 * @param status 보내지 않았으면 {@code null}. 검사는 {@link BookService}가 한다
 */
public record BookChange(boolean titleSent, String title, boolean authorSent, String author, String status) {
}
