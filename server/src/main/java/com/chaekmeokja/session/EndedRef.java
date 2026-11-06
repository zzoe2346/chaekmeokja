package com.chaekmeokja.session;

import java.time.Instant;

/**
 * 끝난 세션의 ID와 끝난 시각(서재 {@code pending}의 해보기 줄, ACT-07).
 *
 * @param id 세션의 내부 ID
 * @param publicId 세션의 공개 ID(se_…)
 * @param bookId 세션의 책 내부 ID
 */
public record EndedRef(long id, String publicId, long bookId, Instant endedAt) {
}
