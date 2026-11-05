package com.chaekmeokja.book;

import java.time.Instant;
import java.util.List;

/**
 * 다른 모듈이 책을 읽고 고치는 공개 인터페이스. library가 서재 홈의 읽는 책과 수를 읽고, session이 독서를 시작한다.
 * 사용자는 내부 ID로 받는다(모듈 사이 참조는 ID 값으로만). 부른 쪽의 트랜잭션에 함께 묶인다.
 */
public interface Books {

	/**
	 * 독서를 시작한다(SES-01). 책 행을 잠그고({@code FOR UPDATE}) 다 읽은 책이면 읽는 중으로 돌리고, {@code last_read_at}을
	 * {@code at}으로 고친다. 잠금은 부른 쪽 트랜잭션이 끝날 때까지 남아, 같은 책의 삭제와 줄을 선다.
	 *
	 * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 책이면 404 NOT_FOUND
	 */
	BookRef startReading(long userId, String bookPublicId, Instant at);

	/** 내부 ID의 공개 ID(bk_…). 없는 책이면 {@code IllegalStateException}(다른 모듈 표의 {@code book_id}는 늘 있는 책이다) */
	String publicId(long bookId);

	/** 읽는 책을 {@code GET /books}와 같은 순서로 최대 {@code limit}권 */
	List<BookSummary> readingBooks(long userId, int limit);

	/** 상태별 책 수 */
	BookCounts countByStatus(long userId);

}
