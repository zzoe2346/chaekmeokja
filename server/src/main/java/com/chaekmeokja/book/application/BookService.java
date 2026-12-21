package com.chaekmeokja.book.application;

import com.chaekmeokja.book.BookChange;
import com.chaekmeokja.book.BookDeleted;
import com.chaekmeokja.book.BookHighlightCounts;
import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.book.OwnedBook;
import com.chaekmeokja.book.domain.Book;
import com.chaekmeokja.book.domain.BookKey;
import com.chaekmeokja.book.domain.BookRepository;
import com.chaekmeokja.book.domain.BookStatus;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.common.pagination.Cursor;
import com.chaekmeokja.common.pagination.CursorPage;
import com.chaekmeokja.common.pagination.PageRequest;
import com.chaekmeokja.user.UserAccounts;
import java.time.Clock;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 책 추가·조회·고치기·지우기({@code POST /books}, {@code GET /books}, {@code DELETE /books/{bookId}}, 고치기는
 * {@link com.chaekmeokja.book.Books#change}로 library의 {@code PATCH /books/{bookId}}가 부른다).
 * 남의 책과 없는 책은 같은 404 NOT_FOUND다(있는지 알려 주지 않는다).
 */
@Service
public class BookService {

    private final BookRepository books;

    private final UserAccounts userAccounts;

    private final PublicIdGenerator ids;

    private final PolicyProperties policies;

    private final ApplicationEventPublisher events;

    private final Clock clock;

    private final ObjectProvider<BookHighlightCounts> highlightCounts;

    BookService(
            BookRepository books,
            UserAccounts userAccounts,
            PublicIdGenerator ids,
            PolicyProperties policies,
            ApplicationEventPublisher events,
            Clock clock,
            ObjectProvider<BookHighlightCounts> highlightCounts) {
        this.highlightCounts = highlightCounts;
        this.books = books;
        this.userAccounts = userAccounts;
        this.ids = ids;
        this.policies = policies;
        this.events = events;
        this.clock = clock;
    }

    /**
     * 같은 책(비교용 키가 같은 책)이 이미 있으면 409 BOOK_DUPLICATE와 그 책 ID. 동시에 와도 유일 인덱스가 하나만 넣는다.
     *
     * 책 찾기로 고른 책이면 ISBN·출판사·표지 주소도 함께 둔다(모두 선택). 같은 책 비교에는 쓰지 않는다.
     *
     * @throws BusinessException 칸이 틀리면 422 VALIDATION_FAILED(아무것도 넣지 않는다)
     */
    @Transactional
    public BookSummary add(String userPublicId, NewBook book) {
        Map<String, String> invalid = new LinkedHashMap<>();
        String cleanTitle = BookText.title(book.title(), policies.bookTitleMaxLength(), invalid);
        String cleanAuthor = BookText.author(book.author(), policies.bookAuthorMaxLength(), invalid);
        String isbn = BookText.optional("isbn", "ISBN", book.isbn(), policies.bookIsbnMaxLength(), invalid);
        String publisher =
                BookText.optional("publisher", "출판사", book.publisher(), policies.bookPublisherMaxLength(), invalid);
        String coverUrl = BookText.coverUrl(book.coverUrl(), policies.bookCoverUrlMaxLength(), invalid);
        if (!invalid.isEmpty()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
        }
        long userId = userId(userPublicId);
        String titleKey = BookKey.of(cleanTitle);
        String authorKey = BookKey.of(cleanAuthor);
        String publicId = ids.generate(IdPrefix.BOOK);
        if (books.insertIfAbsent(
                        publicId,
                        userId,
                        cleanTitle,
                        cleanAuthor,
                        titleKey,
                        authorKey,
                        coverUrl,
                        isbn,
                        publisher,
                        clock.instant())
                == 0) {
            // 넣지 못했으면 같은 책이 이미 커밋돼 있다(READ COMMITTED라 이 문장에서 보인다)
            throw books.findByUserIdAndTitleKeyAndAuthorKey(userId, titleKey, authorKey)
                    .map(BookService::duplicate)
                    .orElseGet(() -> new BusinessException(ErrorCode.BOOK_DUPLICATE));
        }
        return BookSummary.from(owned(publicId, userId));
    }

    /**
     * 내 책 목록. 넘기는 도중 정렬 시각이 바뀌면 겹치거나 빠질 수 있다.
     *
     * @param status {@code reading}·{@code finished}, {@code null}이면 둘 다
     * @throws BusinessException status가 다른 값이면 422 VALIDATION_FAILED
     */
    @Transactional(readOnly = true)
    public CursorPage<ListedBook> list(String userPublicId, String status, PageRequest page) {
        if (status != null && BookStatus.fromValue(status) == null) {
            throw new BusinessException(
                    ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of("status", "reading이나 finished로 보내 주세요")));
        }
        long userId = userId(userPublicId);
        List<Book> fetched = page.cursor() == null
                ? books.findPage(userId, status, page.fetchSize())
                : books.findPageAfter(
                        userId, status, sortedAt(page.cursor()), page.cursor().id(), page.fetchSize());
        CursorPage<Book> rows =
                CursorPage.of(fetched, page, book -> new Cursor(book.sortedAt().toString(), book.publicId()));
        Map<Long, Integer> counts =
                highlightCounts(userId, rows.items().stream().map(Book::id).toList());
        return rows.map(book -> new ListedBook(BookSummary.from(book), counts.getOrDefault(book.id(), 0)));
    }

    /** 문장 수. highlight가 없으면(book만 띄운 테스트) 빈 값이라 모두 0 */
    private Map<Long, Integer> highlightCounts(long userId, List<Long> bookIds) {
        BookHighlightCounts counter = highlightCounts.getIfAvailable();
        return counter == null || bookIds.isEmpty() ? Map.of() : counter.countByBook(userId, bookIds);
    }

    private static Instant sortedAt(Cursor cursor) {
        try {
            return Instant.parse(cursor.value());
        } catch (DateTimeParseException e) {
            throw Cursor.invalid();
        }
    }

    /**
     * 보낸 칸만 바꾼다(LIB-05, LIB-06). 표지 주소·ISBN·출판사도 보낸 칸만 바꾼다(책 찾기에서 고르면 셋을 함께 보낸다). 하나라도 틀리면 아무것도 바꾸지 않고 422 VALIDATION_FAILED.
     * 책 행을 잠그고 고쳐서, 서로 다른 칸을 바꾼 동시 요청이 모두 반영된다.
     *
     * @throws BusinessException 없거나 남의 책이면 404 NOT_FOUND, 바꾼 뒤 다른 책과 같아지면 409 BOOK_DUPLICATE
     */
    @Transactional
    public OwnedBook change(long userId, String bookPublicId, BookChange change) {
        Map<String, String> invalid = new LinkedHashMap<>();
        String title =
                change.titleSent() ? BookText.title(change.title(), policies.bookTitleMaxLength(), invalid) : null;
        String author =
                change.authorSent() ? BookText.author(change.author(), policies.bookAuthorMaxLength(), invalid) : null;
        String isbn = BookText.optional("isbn", "ISBN", change.isbn(), policies.bookIsbnMaxLength(), invalid);
        String publisher =
                BookText.optional("publisher", "출판사", change.publisher(), policies.bookPublisherMaxLength(), invalid);
        String coverUrl = BookText.coverUrl(change.coverUrl(), policies.bookCoverUrlMaxLength(), invalid);
        BookStatus status = change.status() == null ? null : BookStatus.fromValue(change.status());
        if (change.status() != null && status == null) {
            invalid.put("status", "reading이나 finished로 보내 주세요");
        }
        if (!invalid.isEmpty()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
        }
        Book book = books.findOwnedForUpdate(bookPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        if (change.titleSent() || change.authorSent()) {
            rename(book, change.titleSent() ? title : book.title(), change.authorSent() ? author : book.author());
        }
        if (change.coverUrlSent() || change.isbnSent() || change.publisherSent()) {
            book.changeCatalog(
                    change.coverUrlSent() ? coverUrl : book.coverUrl(),
                    change.isbnSent() ? isbn : book.isbn(),
                    change.publisherSent() ? publisher : book.publisher(),
                    clock.instant());
        }
        if (status == BookStatus.FINISHED) {
            book.finish(clock.instant());
        } else if (status == BookStatus.READING) {
            book.resume(clock.instant());
        }
        return new OwnedBook(book.id(), BookSummary.from(book));
    }

    /** 다른 책과 같아지면 409. 동시에 같은 키로 바꾸는 요청은 유일 인덱스가 막는다(그때는 어느 책인지 알려 주지 않는다) */
    private void rename(Book book, String title, String author) {
        String titleKey = BookKey.of(title);
        String authorKey = BookKey.of(author);
        books.findByUserIdAndTitleKeyAndAuthorKey(book.userId(), titleKey, authorKey)
                .filter(other -> !other.id().equals(book.id()))
                .ifPresent(other -> {
                    throw duplicate(other);
                });
        book.rename(title, author, clock.instant());
        try {
            books.flush();
        } catch (DataIntegrityViolationException e) {
            throw new BusinessException(ErrorCode.BOOK_DUPLICATE);
        }
    }

    /**
     * 책을 바로 지운다(LIB-05, P-DATA-02). 한 트랜잭션에서 {@link BookDeleted}를 동기로 내 듣는 모듈이 자기 행을 지운 뒤
     * {@code books} 행을 지운다. 리스너가 실패하면 아무것도 지워지지 않는다. 책 행을 잠가 같은 책의 PATCH와 줄을 선다.
     *
     * @throws BusinessException 없거나 남의 책이면(이미 지웠어도) 404 NOT_FOUND
     */
    @Transactional
    public void delete(String userPublicId, String bookPublicId) {
        Book book = books.findOwnedForUpdate(bookPublicId, userId(userPublicId))
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        deleteLocked(book);
    }

    /**
     * 잠근 책 하나를 지운다. {@link BookDeleted}를 내 듣는 모듈이 자기 행을 지운 뒤 책 행을 지운다. 책 삭제(LIB-05)와 계정 완전
     * 삭제(P-DATA-01, {@code BookAccountPurgingListener})가 같은 길을 쓴다. 트랜잭션 안에서 부른다
     */
    void deleteLocked(Book book) {
        events.publishEvent(new BookDeleted(book.id()));
        books.delete(book);
    }

    private Book owned(String bookPublicId, long userId) {
        return books.findByPublicIdAndUserId(bookPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
    }

    /** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
    private long userId(String userPublicId) {
        return userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
    }

    static BusinessException duplicate(Book existing) {
        return new BusinessException(ErrorCode.BOOK_DUPLICATE, Map.of("bookId", existing.publicId()));
    }
}
