package com.chaekmeokja.library.application;

import java.time.Instant;

/**
 * 서재 홈의 정리할 독서 한 줄 중 해보기({@code type: action}, ACT-07). 고르다 만 제안이 있는 세션이다.
 *
 * @param sessionId 세션의 공개 ID(se_…)
 * @param suggestionCount 지금 고를 수 있는 제안 수
 */
public record PendingSuggestion(String sessionId, String bookTitle, int suggestionCount, Instant endedAt)
		implements PendingLine {
}
