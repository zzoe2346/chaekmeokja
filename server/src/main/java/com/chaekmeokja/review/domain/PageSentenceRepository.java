package com.chaekmeokja.review.domain;

import java.util.Collection;
import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;

public interface PageSentenceRepository extends JpaRepository<PageSentence, Long> {

	/** 그 사진들의 문장, 사진 → {@code idx} 순 */
	List<PageSentence> findByImageIdInOrderByImageIdAscIdxAsc(Collection<Long> imageIds);

}
