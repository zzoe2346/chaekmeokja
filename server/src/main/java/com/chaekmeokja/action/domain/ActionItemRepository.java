package com.chaekmeokja.action.domain;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;

/**
 * 해보기 행. 찾는 메서드는 세션이나 사용자 ID를 함께 받는다.
 */
public interface ActionItemRepository extends JpaRepository<ActionItem, Long> {

	/** 그 세션의 그 상태 행, 자리 순 */
	List<ActionItem> findBySessionIdAndStatusOrderBySlotAsc(Long sessionId, String status);

}
