package com.chaekmeokja.book.application;

import java.util.List;

import com.chaekmeokja.book.BookCounts;
import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.book.domain.BookRepository;
import com.chaekmeokja.book.domain.BookStatus;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@link Books} 구현. 부른 쪽의 트랜잭션에 함께 묶인다.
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

}
