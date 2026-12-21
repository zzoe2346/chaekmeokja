package com.chaekmeokja.book;

/**
 * {@code PATCH /books/{bookId}}로 바꿀 칸. 보내지 않은 칸은 그대로 둔다.
 *
 * @param titleSent 제목을 보냈나. 보낸 {@code null}은 422다
 * @param authorSent 저자를 보냈나. 보낸 {@code null}·빈 문자열은 저자를 지운다
 * @param status 보내지 않았으면 {@code null}. 검사는 {@code Books.change}가 한다
 * @param coverUrlSent 표지 주소를 보냈나. 보낸 {@code null}·빈 문자열은 지운다. ISBN·출판사도 같다(칸마다 따로).
 * 책 찾기에서 다른 책을 고르면 앱이 셋을 함께 보낸다
 */
public record BookChange(
        boolean titleSent,
        String title,
        boolean authorSent,
        String author,
        String status,
        boolean coverUrlSent,
        String coverUrl,
        boolean isbnSent,
        String isbn,
        boolean publisherSent,
        String publisher) {

    /** 표지 칸 없이 제목·저자·상태만 */
    public BookChange(boolean titleSent, String title, boolean authorSent, String author, String status) {
        this(titleSent, title, authorSent, author, status, false, null, false, null, false, null);
    }
}
