package com.chaekmeokja.book;

/**
 * {@code PATCH /books/{bookId}}로 바꿀 칸. 보내지 않은 칸은 그대로 둔다.
 *
 * @param titleSent 제목을 보냈나. 보낸 {@code null}은 422다
 * @param authorSent 저자를 보냈나. 보낸 {@code null}·빈 문자열은 저자를 지운다
 * @param status 보내지 않았으면 {@code null}. 검사는 {@code Books.change}가 한다
 * @param catalogSent 표지 주소·ISBN·출판사 중 하나라도 보냈나. 보냈으면 셋을 함께 바꾼다(보내지 않은 칸과 {@code null}은 지운다).
 * 책 찾기에서 다른 책을 고른 경우다
 */
public record BookChange(boolean titleSent, String title, boolean authorSent, String author, String status,
		boolean catalogSent, String coverUrl, String isbn, String publisher) {

	/** 표지 칸 없이 제목·저자·상태만 */
	public BookChange(boolean titleSent, String title, boolean authorSent, String author, String status) {
		this(titleSent, title, authorSent, author, status, false, null, null, null);
	}

}
