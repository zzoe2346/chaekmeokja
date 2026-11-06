package com.chaekmeokja.book.application;

import com.chaekmeokja.book.BookSummary;

/** 목록의 책 한 권과 남긴 문장 수({@code GET /books}, LIB-01) */
public record ListedBook(BookSummary book, int highlightCount) {
}
