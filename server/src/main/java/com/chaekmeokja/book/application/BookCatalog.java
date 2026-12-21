package com.chaekmeokja.book.application;

import java.util.List;

/**
 * 바깥 책 검색(카카오). 구현은 {@code infra}에 있다.
 */
public interface BookCatalog {

    /**
     * 제목으로 찾은 책을 최대 {@code size}권. 다시 보내지 않는다.
     *
     * @throws BookCatalogException 키가 없거나, 바깥이 실패·시간 초과했을 때
     */
    List<FoundBook> search(String query, int size);

    /** 바깥 책 검색을 쓰지 못했다. 메시지에 검색어나 키를 넣지 않는다 */
    class BookCatalogException extends RuntimeException {

        public BookCatalogException(String message) {
            super(message);
        }
    }
}
