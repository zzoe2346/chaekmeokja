package com.chaekmeokja.review.domain;

import java.util.Collection;
import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface PageSentenceRepository extends JpaRepository<PageSentence, Long> {

	/** 그 사진들의 문장, 사진 → {@code idx} 순 */
	List<PageSentence> findByImageIdInOrderByImageIdAscIdxAsc(Collection<Long> imageIds);

	/** 다시 찍기로 바뀐 사진의 문장을 지운다(REV-08) */
	@Modifying(flushAutomatically = true)
	@Query("delete from PageSentence s where s.imageId = :imageId")
	int deleteByImage(Long imageId);

	/** 그 사진의 {@code idx}가 {@code from}~{@code to}인 문장, {@code idx} 순(MY-05 맥락) */
	List<PageSentence> findByImageIdAndIdxBetweenOrderByIdxAsc(Long imageId, int from, int to);

}
