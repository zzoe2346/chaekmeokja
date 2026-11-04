package com.chaekmeokja.book.application;

import java.time.Clock;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import com.chaekmeokja.book.BookSummary;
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

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 책 추가·조회({@code POST /books}, {@code GET /books}, {@code GET /books/{bookId}}, docs/work/2026-11-04-book-library/spec.md).
 * 남의 책과 없는 책은 같은 404 NOT_FOUND다(있는지 알려 주지 않는다).
 */
@Service
public class BookService {

	private final BookRepository books;

	private final UserAccounts userAccounts;

	private final PublicIdGenerator ids;

	private final PolicyProperties policies;

	private final Clock clock;

	BookService(BookRepository books, UserAccounts userAccounts, PublicIdGenerator ids, PolicyProperties policies,
			Clock clock) {
		this.books = books;
		this.userAccounts = userAccounts;
		this.ids = ids;
		this.policies = policies;
		this.clock = clock;
	}

	/**
	 * 같은 책(비교용 키가 같은 책)이 이미 있으면 409 BOOK_DUPLICATE와 그 책 ID. 동시에 와도 유일 인덱스가 하나만 넣는다.
	 *
	 * @throws BusinessException 제목·저자가 틀리면 422 VALIDATION_FAILED(아무것도 넣지 않는다)
	 */
	@Transactional
	public BookSummary add(String userPublicId, String title, String author) {
		Map<String, String> invalid = new LinkedHashMap<>();
		String cleanTitle = BookText.title(title, policies.bookTitleMaxLength(), invalid);
		String cleanAuthor = BookText.author(author, policies.bookAuthorMaxLength(), invalid);
		if (!invalid.isEmpty()) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
		}
		long userId = userId(userPublicId);
		String titleKey = BookKey.of(cleanTitle);
		String authorKey = BookKey.of(cleanAuthor);
		String publicId = ids.generate(IdPrefix.BOOK);
		if (books.insertIfAbsent(publicId, userId, cleanTitle, cleanAuthor, titleKey, authorKey, clock.instant()) == 0) {
			// 넣지 못했으면 같은 책이 이미 커밋돼 있다(READ COMMITTED라 이 문장에서 보인다)
			throw books.findByUserIdAndTitleKeyAndAuthorKey(userId, titleKey, authorKey)
				.map(BookService::duplicate)
				.orElseGet(() -> new BusinessException(ErrorCode.BOOK_DUPLICATE));
		}
		return BookSummary.from(owned(publicId, userId));
	}

	/**
	 * 내 책 목록. 넘기는 도중 정렬 시각이 바뀌면 겹치거나 빠질 수 있다(spec "페이지네이션 공통 도구").
	 *
	 * @param status {@code reading}·{@code finished}, {@code null}이면 둘 다
	 * @throws BusinessException status가 다른 값이면 422 VALIDATION_FAILED
	 */
	@Transactional(readOnly = true)
	public CursorPage<BookSummary> list(String userPublicId, String status, PageRequest page) {
		if (status != null && BookStatus.fromValue(status) == null) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED,
					Map.of("fields", Map.of("status", "reading이나 finished로 보내 주세요")));
		}
		long userId = userId(userPublicId);
		List<Book> fetched = page.cursor() == null ? books.findPage(userId, status, page.fetchSize())
				: books.findPageAfter(userId, status, sortedAt(page.cursor()), page.cursor().id(), page.fetchSize());
		return CursorPage.of(fetched, page, book -> new Cursor(book.sortedAt().toString(), book.publicId()))
			.map(BookSummary::from);
	}

	private static Instant sortedAt(Cursor cursor) {
		try {
			return Instant.parse(cursor.value());
		}
		catch (DateTimeParseException e) {
			throw Cursor.invalid();
		}
	}

	/** @throws BusinessException 없거나 남의 책이면 404 NOT_FOUND */
	@Transactional(readOnly = true)
	public BookSummary get(String userPublicId, String bookPublicId) {
		return BookSummary.from(owned(bookPublicId, userId(userPublicId)));
	}

	private Book owned(String bookPublicId, long userId) {
		return books.findByPublicIdAndUserId(bookPublicId, userId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	/** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

	static BusinessException duplicate(Book existing) {
		return new BusinessException(ErrorCode.BOOK_DUPLICATE, Map.of("bookId", existing.publicId()));
	}

}
