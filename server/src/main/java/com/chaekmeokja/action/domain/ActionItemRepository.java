package com.chaekmeokja.action.domain;

import java.time.Instant;
import java.util.Collection;
import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 해보기 행. 찾는 메서드는 세션이나 사용자 ID를 함께 받는다.
 */
public interface ActionItemRepository extends JpaRepository<ActionItem, Long> {

	/** 그 세션의 그 상태 행, 자리 순 */
	List<ActionItem> findBySessionIdAndStatusOrderBySlotAsc(Long sessionId, String status);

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

}
