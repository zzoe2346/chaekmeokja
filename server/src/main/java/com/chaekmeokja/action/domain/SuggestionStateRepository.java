package com.chaekmeokja.action.domain;

import java.time.Instant;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 제안 상태 바꾸기는 모두 조건부 UPDATE다(ADR 0014). 바꾼 행 수로 이긴 요청을 가린다. 바꾼 뒤 영속성 문맥을 비우므로, 다시 읽을
 * 때는 {@link #findById}를 새로 부른다.
 */
public interface SuggestionStateRepository extends JpaRepository<SuggestionState, Long> {

	/** 상태 행이 없으면 {@code none}으로 넣는다. 동시에 넣으면 하나만 들어간다 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			INSERT INTO action_suggestion_states (session_id, user_id, status, created_at, updated_at)
			VALUES (:sessionId, :userId, 'none', :now, :now)
			ON CONFLICT (session_id) DO NOTHING
			""", nativeQuery = true)
	int insertIfAbsent(long sessionId, long userId, Instant now);

	/**
	 * 첫 제안의 선점: {@code none}일 때만 {@code generating}으로 바꾸고 시도 번호와 LLM 호출 수를 1 늘린다.
	 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			UPDATE action_suggestion_states
			SET status = 'generating', attempt = attempt + 1, generating_started_at = :now,
			    llm_calls_used = llm_calls_used + 1, updated_at = :now
			WHERE session_id = :sessionId AND llm_calls_used < :callsMax
			  AND (status = 'none' OR (status = 'generating' AND generating_started_at <= :staleBefore))
			""", nativeQuery = true)
	int claimFirst(long sessionId, Instant now, Instant staleBefore, int callsMax);

	/**
	 * 저장: 내 시도 번호가 아직 {@code generating}일 때만 {@code generated}로.
	 * {@code generated_at}은 처음 값을 둔다.
	 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			UPDATE action_suggestion_states
			SET status = 'generated', generating_started_at = NULL, generated_at = COALESCE(generated_at, :now),
			    updated_at = :now
			WHERE session_id = :sessionId AND attempt = :attempt AND status = 'generating'
			""", nativeQuery = true)
	int markGenerated(long sessionId, int attempt, Instant now);

	/** 실패: 내 시도 번호가 아직 {@code generating}일 때만 {@code back}({@code none}·{@code generated})으로 되돌린다 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			UPDATE action_suggestion_states
			SET status = :back, generating_started_at = NULL, updated_at = :now
			WHERE session_id = :sessionId AND attempt = :attempt AND status = 'generating'
			""", nativeQuery = true)
	int revert(long sessionId, int attempt, String back, Instant now);

}
