package com.chaekmeokja.action.domain;

import java.time.Instant;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * 세션 하나의 해보기 제안 상태(ACTION_SUGGESTION_STATES, ADR 0014). 바꾸기는 {@link SuggestionStateRepository}의 조건부
 * UPDATE로만 한다(선점·저장·되돌리기). 이 엔티티는 읽기용이다.
 */
@Entity
@Table(name = "action_suggestion_states")
public class SuggestionState {

	public static final String NONE = "none";

	public static final String GENERATING = "generating";

	public static final String GENERATED = "generated";

	public static final String FINISHED = "finished";

	@Id
	private Long sessionId;

	@Column(nullable = false, updatable = false)
	private Long userId;

	@Column(nullable = false, insertable = false, updatable = false)
	private String status;

	@Column(nullable = false, insertable = false, updatable = false)
	private int attempt;

	@Column(insertable = false, updatable = false)
	private Instant generatingStartedAt;

	@Column(insertable = false, updatable = false)
	private Instant generatedAt;

	@Column(nullable = false, insertable = false, updatable = false)
	private int regenerationsUsed;

	@Column(nullable = false, insertable = false, updatable = false)
	private int llmCallsUsed;

	protected SuggestionState() {
	}

	public long sessionId() {
		return sessionId;
	}

	public String status() {
		return status;
	}

	public int attempt() {
		return attempt;
	}

	public Instant generatingStartedAt() {
		return generatingStartedAt;
	}

	public Instant generatedAt() {
		return generatedAt;
	}

	public int regenerationsUsed() {
		return regenerationsUsed;
	}

	public int llmCallsUsed() {
		return llmCallsUsed;
	}

}
