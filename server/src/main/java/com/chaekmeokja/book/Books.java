package com.chaekmeokja.book;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;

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

    /**
     * 온보딩 예시 책. 같은 책(제목·저자 비교용 키)이 있으면 그 책을, 없으면 읽는 중인 새 책을 넣는다(표지·ISBN·출판사 없음). 어느 쪽이든
     * 책 행을 잠가({@code FOR UPDATE}) 같은 책의 삭제와 줄을 선다. 값은 부르는 쪽이 정한 깨끗한 값이라 검사하지 않는다.
     *
     * @throws com.chaekmeokja.common.error.BusinessException 넣거나 찾은 뒤 그 책이 그사이 지워졌으면 404 NOT_FOUND
     */
    BookRef findOrAdd(long userId, String title, String author);

    /**
     * 책 행을 잠그고({@code FOR UPDATE}) 읽는다. 아무것도 바꾸지 않는다. 서랍의 세션에 책을 붙일 때, 같은 책의 삭제와 줄을 서게 한다.
     *
     * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 책이면 404 NOT_FOUND
     */
    BookRef lockOwned(long userId, String bookPublicId);

    /**
     * 사용자의 책 한 권(LIB-04).
     *
     * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 책이면 404 NOT_FOUND
     */
    OwnedBook find(long userId, String bookPublicId);

    /**
     * 보낸 칸만 바꾼다(LIB-05, LIB-06). 책 행을 잠그고 고친다.
     *
     * @throws com.chaekmeokja.common.error.BusinessException 칸이 틀리면 422 VALIDATION_FAILED, 없거나 남의 책이면 404 NOT_FOUND,
     * 바꾼 뒤 다른 책과 같아지면 409 BOOK_DUPLICATE
     */
    OwnedBook change(long userId, String bookPublicId, BookChange change);

    /**
     * 내부 ID의 공개 ID(bk_…). 그 사이 지운 책이면 빈 값(다른 모듈이 행을 읽은 뒤 책 삭제가 커밋될 수 있다)
     */
    Optional<String> publicId(long bookId);

    /** 내부 ID별 책 제목(REV-13 서재의 정리할 독서). 그 사이 지운 책은 빠진다 */
    Map<Long, String> titles(Collection<Long> bookIds);

    /** 읽는 책을 {@code GET /books}와 같은 순서로 최대 {@code limit}권 */
    List<BookSummary> readingBooks(long userId, int limit);

    /** 상태별 책 수 */
    BookCounts countByStatus(long userId);

    /** 내부 ID별 공개 ID와 제목(MY-01 문장 목록). 그 사이 지운 책은 빠진다 */
    Map<Long, BookName> names(Collection<Long> bookIds);

    /**
     * 제목이나 저자에 {@code q}가 든 그 사용자의 책 내부 ID(MY-02). 대소문자를 가리지 않는 부분 일치이고, {@code %}·{@code _}·{@code \}는
     * 글자 그대로 찾는다.
     */
    List<Long> idsMatching(long userId, String q);

    /** 그 사용자의 책 공개 ID(bk_…)별 내부 ID. 없거나 남의 책은 빠진다 */
    Map<String, Long> idsOf(long userId, Collection<String> bookPublicIds);
}
