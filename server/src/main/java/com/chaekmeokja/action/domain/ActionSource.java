package com.chaekmeokja.action.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;

/**
 * 해보기의 근거 문장 하나(ACTION_SOURCES). 문장은 ID 값으로만 가리킨다.
 *
 * @param highlightId 문장의 내부 ID
 * @param position 근거 순서(세션의 문장 순서), 0부터
 */
@Embeddable
public record ActionSource(@Column(name = "highlight_id", nullable = false) long highlightId,
		@Column(name = "position", nullable = false) int position) {
}
