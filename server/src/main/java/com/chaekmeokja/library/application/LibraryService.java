package com.chaekmeokja.library.application;

import com.chaekmeokja.book.BookCounts;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 서재 홈({@code GET /library}, LIB-01). 다른 모듈의 공개 인터페이스를 모아 응답을 만든다. 표가 없다.
 * book과 session을 부른다. 정리할 독서·오늘의 복습·최근 문장은 그 기능이 공개 인터페이스를 만들 때 더한다.
 */
@Service
public class LibraryService {

	private final Books books;

	private final Sessions sessions;

	private final UserAccounts userAccounts;

	private final PolicyProperties policies;

	LibraryService(Books books, Sessions sessions, UserAccounts userAccounts, PolicyProperties policies) {
		this.books = books;
		this.sessions = sessions;
		this.userAccounts = userAccounts;
		this.policies = policies;
	}

	/**
	 * 수와 목록은 따로 읽는다(READ COMMITTED). 그 사이에 책이 더해지면 한 권 어긋날 수 있고, 다음에 열 때 맞는다.
	 * 열린 세션을 읽을 때 만료 세션을 닫으므로(SES-04) 쓰기 트랜잭션이다.
	 */
	@Transactional
	public Library find(String userPublicId) {
		long userId = userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
		BookCounts counts = books.countByStatus(userId);
		return new Library(sessions.openSession(userId).orElse(null), books.readingBooks(userId, policies.libraryReadingBooksLimit()), counts.reading(),
				counts.finished());
	}

}
