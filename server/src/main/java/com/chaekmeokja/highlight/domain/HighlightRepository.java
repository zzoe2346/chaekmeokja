package com.chaekmeokja.highlight.domain;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;

public interface HighlightRepository extends JpaRepository<Highlight, Long> {

	/** 그 세션의 그 상태 문장, 만든 순서 */
	List<Highlight> findBySessionIdAndReviewStatusOrderByIdAsc(Long sessionId, String reviewStatus);

	/** 그 세션의 그 상태 문장 중 지우지 않은 것, 만든 순서 */
	List<Highlight> findBySessionIdAndReviewStatusAndDeletedAtIsNullOrderByIdAsc(Long sessionId, String reviewStatus);

}
