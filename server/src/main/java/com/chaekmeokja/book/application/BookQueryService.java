package com.chaekmeokja.book.application;

import java.time.Instant;
import java.util.List;

import com.chaekmeokja.book.BookCounts;
import com.chaekmeokja.book.BookRef;
import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.book.domain.Book;
import com.chaekmeokja.book.domain.BookRepository;
import com.chaekmeokja.book.domain.BookStatus;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@link Books} 구현. 부른 쪽의 트랜잭션에 함께 묶인다. 남의 책과 없는 책은 같은 404 NOT_FOUND다.
 */
@Service
class BookQueryService implements Books {

	private final BookRepository books;

	BookQueryService(BookRepository books) {
		this.books = books;
	}

	@Override
	@Transactional(readOnly = true)
	public List<BookSummary> readingBooks(long userId, int limit) {
		return books.findPage(userId, BookStatus.READING.value(), limit).stream().map(BookSummary::from).toList();
	}

	@Override
	@Transactional(readOnly = true)
	public BookCounts countByStatus(long userId) {
		return new BookCounts(books.countByUserIdAndStatus(userId, BookStatus.READING),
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
	@Transactional(readOnly = true)
	public String publicId(long bookId) {
		return books.findById(bookId)
			.map(Book::publicId)
			.orElseThrow(() -> new IllegalStateException("없는 책 " + bookId));
	}

}
