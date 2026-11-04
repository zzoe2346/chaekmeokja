package com.chaekmeokja.book;

/**
 * 사용자의 책 한 권과 그 내부 ID. library가 책 상세를 모을 때 다른 모듈(session)에 내부 ID로 묻는다.
 *
 * @param id 내부 ID(다른 모듈 표의 {@code book_id})
 */
public record OwnedBook(long id, BookSummary book) {
}
