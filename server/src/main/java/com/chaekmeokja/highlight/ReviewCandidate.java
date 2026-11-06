package com.chaekmeokja.highlight;

import java.time.Instant;

/**
 * 오늘의 복습 문장 후보(reminder, P-RVW-03).
 *
 * @param id 문장의 내부 ID
 * @param createdAt 남긴 시각. 한 번도 뽑히지 않은 문장은 먼저 남긴 것부터 고른다
 */
public record ReviewCandidate(long id, Instant createdAt) {
}
