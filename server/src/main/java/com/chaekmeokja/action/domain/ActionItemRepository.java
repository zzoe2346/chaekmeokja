package com.chaekmeokja.action.domain;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

import jakarta.persistence.LockModeType;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 해보기 행. 찾는 메서드는 세션이나 사용자 ID를 함께 받는다.
 */
public interface ActionItemRepository extends JpaRepository<ActionItem, Long> {

	/** 그 세션의 그 상태 행, 자리 순 */
	List<ActionItem> findBySessionIdAndStatusOrderBySlotAsc(Long sessionId, String status);

	/** 사용자의 저장한 해보기(todo·done) 하나. 지운 것은 없다 */
	@Query("""
			SELECT a FROM ActionItem a WHERE a.publicId = :publicId AND a.userId = :userId
			  AND a.status IN ('todo', 'done') AND a.deletedAt IS NULL
			""")
	Optional<ActionItem> findSaved(String publicId, Long userId);

	/** {@link #findSaved}를 잠가 읽는다({@code FOR UPDATE}). 고치기·지우기가 겹쳐도 한쪽이 덮지 않게 */
	@Lock(LockModeType.PESSIMISTIC_WRITE)
	@Query("""
			SELECT a FROM ActionItem a WHERE a.publicId = :publicId AND a.userId = :userId
			  AND a.status IN ('todo', 'done') AND a.deletedAt IS NULL
			""")
	Optional<ActionItem> findSavedForUpdate(String publicId, Long userId);

	/** 사용자의 저장한 해보기(todo·done) 하나, 지운 것도(지우기·되살리기). 잠가 읽는다 */
	@Lock(LockModeType.PESSIMISTIC_WRITE)
	@Query("""
			SELECT a FROM ActionItem a WHERE a.publicId = :publicId AND a.userId = :userId
			  AND a.status IN ('todo', 'done')
			""")
	Optional<ActionItem> findSavedWithDeleted(String publicId, Long userId);

	/**
	 * 목록 한 쪽(MY-06): {@code todo}는 {@code saved_at}, {@code done}은 {@code done_at} 내림차순, 같으면 내부 ID 내림차순.
	 * 커서가 있으면 그 항목(공개 ID) 뒤부터. 책을 주면 그 책만.
	 */
	@Query(value = """
			SELECT a.* FROM action_items a
			WHERE a.user_id = :userId AND a.status = :status AND a.deleted_at IS NULL
			  AND (cast(:bookId AS bigint) IS NULL OR a.book_id = :bookId)
			  AND (cast(:afterId AS text) IS NULL
			       OR (CASE WHEN :status = 'done' THEN a.done_at ELSE a.saved_at END, a.id)
			          < (cast(:afterTime AS timestamptz), (SELECT c.id FROM action_items c WHERE c.public_id = :afterId)))
			ORDER BY CASE WHEN :status = 'done' THEN a.done_at ELSE a.saved_at END DESC, a.id DESC
			LIMIT :limit
			""", nativeQuery = true)
	List<ActionItem> findPage(Long userId, String status, Long bookId, Instant afterTime, String afterId, int limit);

	/** 사용자(책을 주면 그 책)의 지우지 않은 해보기 수, 이 상태로 */
	@Query("""
			SELECT count(a) FROM ActionItem a WHERE a.userId = :userId AND a.status = :status AND a.deletedAt IS NULL
			  AND (:bookId IS NULL OR a.bookId = :bookId)
			""")
	long countSaved(Long userId, String status, Long bookId);

	/** 세션마다 {@code proposed} 수: [session_id, count] */
	@Query("""
			SELECT a.sessionId, count(a) FROM ActionItem a WHERE a.sessionId IN :sessionIds AND a.status = 'proposed'
			GROUP BY a.sessionId
			""")
	List<Object[]> countProposed(Collection<Long> sessionIds);

	/** 세션을 지울 때(LIB-05) 그 세션들의 해보기를 지운다. 근거({@code action_sources})는 FK가 함께 지운다 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = "DELETE FROM action_items WHERE session_id IN (:sessionIds)", nativeQuery = true)
	int deleteBySessions(Collection<Long> sessionIds);

	/** 그 세션의 이 상태들인 지우지 않은 행, 자리 순 */
	List<ActionItem> findBySessionIdAndStatusInAndDeletedAtIsNullOrderBySlotAsc(Long sessionId, Collection<String> statuses);

	/**
	 * 다시 제안: 남기지 않은 {@code proposed}를 {@code replaced}로. 새 제안을 넣기 전에 불러야 자리 유일 인덱스에 걸리지 않는다.
	 * {@code keepIds}가 비지 않게 부르는 쪽이 없는 ID(-1)를 하나 넣는다.
	 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query("""
			UPDATE ActionItem a SET a.status = 'replaced', a.updatedAt = :now
			WHERE a.sessionId = :sessionId AND a.status = 'proposed' AND a.id NOT IN :keepIds
			""")
	int replaceProposedExcept(Long sessionId, Collection<Long> keepIds, Instant now);

	/** 이 문장이 출처인 그 사용자의 저장한 해보기(todo·done, 지운 것 빼고), {@code saved_at} 내림차순, 같으면 내부 ID 내림차순(MY-03) */
	@Query(value = """
			SELECT a.* FROM action_items a
			JOIN action_sources s ON s.action_id = a.id
			WHERE s.highlight_id = :highlightId AND a.user_id = :userId
			  AND a.status IN ('todo', 'done') AND a.deleted_at IS NULL
			ORDER BY a.saved_at DESC, a.id DESC
			""", nativeQuery = true)
	List<ActionItem> findSavedBySource(Long userId, Long highlightId);

}
