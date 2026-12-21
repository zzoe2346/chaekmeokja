package com.chaekmeokja.book.application;

import com.chaekmeokja.book.BookChange;
import com.chaekmeokja.book.BookCounts;
import com.chaekmeokja.book.BookName;
import com.chaekmeokja.book.BookRef;
import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.book.OwnedBook;
import com.chaekmeokja.book.domain.Book;
import com.chaekmeokja.book.domain.BookKey;
import com.chaekmeokja.book.domain.BookRepository;
import com.chaekmeokja.book.domain.BookStatus;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.common.pagination.LikePattern;
import java.time.Clock;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@link Books} 구현. 부른 쪽의 트랜잭션에 함께 묶인다. 남의 책과 없는 책은 같은 404 NOT_FOUND다.
 */
@Service
class BookQueryService implements Books {

    private final BookRepository books;

    private final BookService bookService;

    private final PublicIdGenerator ids;

    private final Clock clock;

    BookQueryService(BookRepository books, BookService bookService, PublicIdGenerator ids, Clock clock) {
        this.books = books;
        this.bookService = bookService;
        this.ids = ids;
        this.clock = clock;
    }

    @Override
    @Transactional(readOnly = true)
    public List<BookSummary> readingBooks(long userId, int limit) {
        return books.findPage(userId, BookStatus.READING.value(), limit).stream()
                .map(BookSummary::from)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public BookCounts countByStatus(long userId) {
        return new BookCounts(
                books.countByUserIdAndStatus(userId, BookStatus.READING),
                books.countByUserIdAndStatus(userId, BookStatus.FINISHED));
    }

    @Override
    @Transactional
    public BookRef startReading(long userId, String bookPublicId, Instant at) {
        Book book = books.findOwnedForUpdate(bookPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        book.startReading(at);
        return new BookRef(book.id(), book.publicId());
    }

    @Override
    @Transactional
    public BookRef findOrAdd(long userId, String title, String author) {
        String titleKey = BookKey.of(title);
        String authorKey = BookKey.of(author);
        Instant now = clock.instant();
        // 넣지 못했으면 같은 책이 이미 커밋돼 있다(READ COMMITTED라 아래 문장에서 보인다)
        books.insertIfAbsent(
                ids.generate(IdPrefix.BOOK), userId, title, author, titleKey, authorKey, null, null, null, now);
        String publicId = books.findByUserIdAndTitleKeyAndAuthorKey(userId, titleKey, authorKey)
                .map(Book::publicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        return lockOwned(userId, publicId);
    }

    @Override
    @Transactional
    public BookRef lockOwned(long userId, String bookPublicId) {
        Book book = books.findOwnedForUpdate(bookPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        return new BookRef(book.id(), book.publicId());
    }

    @Override
    @Transactional(readOnly = true)
    public OwnedBook find(long userId, String bookPublicId) {
        Book book = books.findByPublicIdAndUserId(bookPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        return new OwnedBook(book.id(), BookSummary.from(book));
    }

    @Override
    public OwnedBook change(long userId, String bookPublicId, BookChange change) {
        return bookService.change(userId, bookPublicId, change);
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<String> publicId(long bookId) {
        return books.findById(bookId).map(Book::publicId);
    }

    @Override
    @Transactional(readOnly = true)
    public Map<Long, String> titles(Collection<Long> bookIds) {
        return books.findAllById(bookIds).stream().collect(Collectors.toMap(Book::id, Book::title));
    }

    @Override
    @Transactional(readOnly = true)
    public Map<Long, BookName> names(Collection<Long> bookIds) {
        return books.findAllById(bookIds).stream()
                .collect(Collectors.toMap(Book::id, b -> new BookName(b.publicId(), b.title())));
    }

    @Override
    @Transactional(readOnly = true)
    public List<Long> idsMatching(long userId, String q) {
        return books.findIdsMatching(userId, LikePattern.contains(q));
    }

    @Override
    @Transactional(readOnly = true)
    public Map<String, Long> idsOf(long userId, Collection<String> bookPublicIds) {
        if (bookPublicIds.isEmpty()) {
            return Map.of();
        }
        return books.findByUserIdAndPublicIdIn(userId, bookPublicIds).stream()
                .collect(Collectors.toMap(Book::publicId, Book::id));
    }
}
