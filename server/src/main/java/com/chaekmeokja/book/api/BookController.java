package com.chaekmeokja.book.api;

import com.chaekmeokja.book.application.BookSearchService;
import com.chaekmeokja.book.application.BookService;
import com.chaekmeokja.book.application.NewBook;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.pagination.CursorPage;
import com.chaekmeokja.common.pagination.PageRequest;
import java.security.Principal;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * 책. 로그인이 필요하다. {@code GET·PATCH /books/{bookId}}는 세션을 함께
 * 보여 주므로 library가 맡는다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
 */
@RestController
@RequestMapping("/books")
class BookController {

    private final BookService bookService;

    private final BookSearchService bookSearchService;

    private final PolicyProperties policies;

    BookController(BookService bookService, BookSearchService bookSearchService, PolicyProperties policies) {
        this.bookService = bookService;
        this.bookSearchService = bookSearchService;
        this.policies = policies;
    }

    /** LIB-03. 201 + 책 한 권 */
    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    BookResponse add(Principal principal, @RequestBody AddBookRequest request) {
        return BookResponse.from(bookService.add(
                principal.getName(),
                new NewBook(
                        request.title(), request.author(), request.isbn(), request.publisher(), request.coverUrl())));
    }

    /** 책 찾기(카카오). 제목으로 찾아 고를 책을 준다. 키가 없거나 카카오가 실패하면 503 BOOK_SEARCH_UNAVAILABLE */
    @GetMapping("/search")
    BookSearchResponse search(Principal principal, @RequestParam(required = false) String query) {
        return BookSearchResponse.from(bookSearchService.search(principal.getName(), query));
    }

    /** LIB-01. limit은 숫자가 아니어도 422로 답하려고 문자열로 받는다 */
    @GetMapping
    CursorPage<BookResponse> list(
            Principal principal,
            @RequestParam(required = false) String status,
            @RequestParam(required = false) String cursor,
            @RequestParam(required = false) String limit) {
        return bookService
                .list(principal.getName(), status, PageRequest.of(cursor, limit, policies))
                .map(BookResponse::from);
    }

    /** LIB-05. 204, 본문 없음 */
    @DeleteMapping("/{bookId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void delete(Principal principal, @PathVariable String bookId) {
        bookService.delete(principal.getName(), bookId);
    }
}
