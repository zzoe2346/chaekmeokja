package com.chaekmeokja.action.domain;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

import jakarta.persistence.LockModeType;

import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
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

	/**
	 * 다시 제안의 선점: {@code generated}이고 다시 제안 횟수와 LLM 호출 수가 상한 밑일 때만 {@code generating}으로 바꾼다.
	 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			UPDATE action_suggestion_states
			SET status = 'generating', attempt = attempt + 1, generating_started_at = :now,
			    llm_calls_used = llm_calls_used + 1, updated_at = :now
			WHERE session_id = :sessionId AND status = 'generated'
			  AND regenerations_used < :regenerationsMax AND llm_calls_used < :callsMax
			""", nativeQuery = true)
	int claimRegenerate(long sessionId, Instant now, int regenerationsMax, int callsMax);

	/** 다시 제안 저장: 내 시도 번호가 아직 {@code generating}일 때만 {@code generated}로, 다시 제안 횟수 +1 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			UPDATE action_suggestion_states
			SET status = 'generated', generating_started_at = NULL, regenerations_used = regenerations_used + 1,
			    updated_at = :now
			WHERE session_id = :sessionId AND attempt = :attempt AND status = 'generating'
			""", nativeQuery = true)
	int markRegenerated(long sessionId, int attempt, Instant now);

	/**
	 * 멈춘 다시 제안 풀기: 오래된 {@code generating}인데 {@code proposed} 제안이 있으면 다시 제안이 멈춘 것이다. 첫 제안 선점이
	 * 가져가 제안을 또 넣지 않게, 저장된 제안 그대로 {@code generated}로 되돌린다.
	 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			UPDATE action_suggestion_states st
			SET status = 'generated', generating_started_at = NULL, updated_at = :now
			WHERE st.session_id = :sessionId AND st.status = 'generating' AND st.generating_started_at <= :staleBefore
			  AND EXISTS (SELECT 1 FROM action_items a WHERE a.session_id = st.session_id AND a.status = 'proposed')
			""", nativeQuery = true)
	int releaseStaleRegenerate(long sessionId, Instant staleBefore, Instant now);

	/** finish: 상태 행을 잠근다(다시 제안의 선점·저장과 겹치지 않게). 없으면 빈 값 */
	@Lock(LockModeType.PESSIMISTIC_WRITE)
	@Query("SELECT s FROM SuggestionState s WHERE s.sessionId = :sessionId")
	Optional<SuggestionState> lockBySessionId(Long sessionId);

	/** finish 마침: {@code generated}일 때만 {@code finished}로 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			UPDATE action_suggestion_states SET status = 'finished', updated_at = :now
			WHERE session_id = :sessionId AND status = 'generated'
			""", nativeQuery = true)
	int markFinished(long sessionId, Instant now);

	/** 서재 pending: 그 사용자의 {@code generated} 상태, 처음 만든 시각 최근 순 */
	List<SuggestionState> findByUserIdAndStatusOrderByGeneratedAtDesc(Long userId, String status, Limit limit);

	long countByUserIdAndStatus(Long userId, String status);

	/** 세션을 지울 때(LIB-05) 그 세션들의 상태 행을 지운다 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = "DELETE FROM action_suggestion_states WHERE session_id IN (:sessionIds)", nativeQuery = true)
	int deleteBySessions(Collection<Long> sessionIds);

}
