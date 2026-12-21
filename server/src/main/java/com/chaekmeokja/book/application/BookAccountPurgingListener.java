package com.chaekmeokja.book.application;

import com.chaekmeokja.book.domain.Book;
import com.chaekmeokja.book.domain.BookRepository;
import com.chaekmeokja.user.AccountPurging;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 계정을 완전히 지울 때 그 계정의 책을 모두 지운다(P-DATA-01). 책마다 책 삭제(LIB-05)와 같은 길이라, 세션·사진(저장소 파일은 지울
 * 목록으로)·문장이 함께 지워진다. user가 사용자 행을 잠근 뒤 같은 트랜잭션에서 낸 {@link AccountPurging}을 동기로 받는다.
 */
@Component
class BookAccountPurgingListener {

    private final BookRepository books;

    private final BookService bookService;

    BookAccountPurgingListener(BookRepository books, BookService bookService) {
        this.books = books;
        this.bookService = bookService;
    }

    @EventListener
    @Transactional
    public void on(AccountPurging event) {
        for (Book book : books.findAllOwnedForUpdate(event.userId())) {
            bookService.deleteLocked(book);
        }
    }
}
