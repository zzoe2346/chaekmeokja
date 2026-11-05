package com.chaekmeokja.book;

/**
 * 다른 모듈이 책을 가리키는 값. 표에는 내부 ID를, API에는 공개 ID를 쓴다.
 *
 * @param id 내부 ID(다른 모듈 표의 {@code book_id})
 * @param publicId 밖으로 내보내는 ID(bk_…)
 */
public record BookRef(long id, String publicId) {
}
