package com.chaekmeokja.book;

import java.util.List;

/**
 * 다른 모듈이 책을 읽는 공개 인터페이스. library가 서재 홈의 읽는 책과 수를 읽는다.
 * 사용자는 내부 ID로 받는다(모듈 사이 참조는 ID 값으로만).
 */
public interface Books {

	/** 읽는 책을 {@code GET /books}와 같은 순서로 최대 {@code limit}권 */
	List<BookSummary> readingBooks(long userId, int limit);

	/** 상태별 책 수 */
	BookCounts countByStatus(long userId);

}
