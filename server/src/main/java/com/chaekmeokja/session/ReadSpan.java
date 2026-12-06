package com.chaekmeokja.session;

import java.time.Instant;

/**
 * 끝난 독서 한 번(기록 탭의 달별 기록). 책은 내부 ID로 둔다.
 *
 * @param bookId 책 내부 ID
 * @param startedAt 시작한 시각. 어느 날, 어느 때 읽었는지는 이 시각의 사용자 현지 날짜·시로 셈한다
 * @param readSeconds 읽은 시간(초). 자동 종료된 세션은 끝난 시각까지 센다
 */
public record ReadSpan(long bookId, Instant startedAt, long readSeconds) {
}
