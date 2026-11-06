package com.chaekmeokja.action;

import java.time.Instant;

/**
 * 고르다 만 제안이 있는 세션 하나(서재 {@code pending}의 {@code type: action}, ACT-07).
 *
 * @param sessionId 세션의 내부 ID
 * @param suggestionCount 지금 {@code proposed}인 제안 수
 * @param generatedAt 처음 제안을 만든 시각
 */
public record PendingAction(long sessionId, int suggestionCount, Instant generatedAt) {
}
