package com.chaekmeokja.session;

import java.time.Instant;

/**
 * 끝난 세션 한 줄(책 상세의 {@code sessions}, LIB-04).
 *
 * @param id 세션의 공개 ID(se_…)
 * @param readSeconds 읽은 시간(초)
 */
public record EndedSession(String id, Instant startedAt, Instant endedAt, long readSeconds) {
}
