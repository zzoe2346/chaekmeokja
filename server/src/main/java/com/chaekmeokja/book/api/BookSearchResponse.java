package com.chaekmeokja.book.api;

import com.chaekmeokja.book.application.FoundBook;
import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * {@code GET /books/search}. 고른 책의 칸을 그대로 {@code POST /books}에 보내면 된다. 페이지를 넘기지 않는다.
 */
record BookSearchResponse(List<Item> items) {

    static BookSearchResponse from(List<FoundBook> books) {
        return new BookSearchResponse(books.stream().map(Item::from).toList());
    }

    /**
     * 찾은 책 한 권. 없는 칸은 내보내지 않는다.
     *
     * @param authors 없으면 빈 목록
     * @param isbn ISBN13, 없으면 ISBN10
     * @param coverUrl 절대 https 주소. 앱이 받아 캐시한다
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    record Item(
            String title,
            List<String> authors,
            @Nullable String publisher,
            @Nullable String isbn,
            @Nullable String coverUrl) {

        static Item from(FoundBook book) {
            return new Item(book.title(), book.authors(), book.publisher(), book.isbn(), book.coverUrl());
        }
    }
}
