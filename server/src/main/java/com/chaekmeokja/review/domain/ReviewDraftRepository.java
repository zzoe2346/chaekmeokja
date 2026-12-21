package com.chaekmeokja.review.domain;

import java.util.Collection;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface ReviewDraftRepository extends JpaRepository<ReviewDraft, Long> {

    List<ReviewDraft> findByImageIdIn(Collection<Long> imageIds);

    /** 다시 찍기로 바뀐 사진의 임시 저장을 지운다(REV-08) */
    @Modifying(flushAutomatically = true)
    @Query("delete from ReviewDraft d where d.imageId = :imageId")
    int deleteByImage(Long imageId);
}
