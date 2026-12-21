package com.chaekmeokja.job.domain;

import java.time.Instant;
import java.util.Collection;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface ProcessingJobRepository extends JpaRepository<ProcessingJob, Long> {

    /**
     * 사진 분석 작업을 넣는다. 그 사진의 작업이 이미 있으면 0행(부분 유일 인덱스 {@code ux_processing_jobs_analyze}).
     * 다른 트랜잭션이 넣은 것이 아직 커밋 전이면 그 결과를 기다린다.
     */
    @Modifying
    @Query(value = """
			INSERT INTO processing_jobs (job_type, image_id, status, attempts, run_after, created_at, updated_at)
			VALUES ('analyze_photo', :imageId, 'queued', 0, :now, :now, :now)
			ON CONFLICT (image_id) WHERE job_type = 'analyze_photo' DO NOTHING
			""", nativeQuery = true)
    int insertAnalyzePhoto(long imageId, Instant now);

    /**
     * 문장 임베딩 작업을 넣는다. 그 문장에 {@code queued} 작업이 이미 있으면 0행(부분 유일 인덱스 {@code ux_processing_jobs_embed_queued}).
     * 다른 트랜잭션이 넣은 것이 아직 커밋 전이면 그 결과를 기다린다.
     */
    @Modifying
    @Query(value = """
			INSERT INTO processing_jobs (job_type, highlight_id, status, attempts, run_after, created_at, updated_at)
			VALUES ('embed_highlight', :highlightId, 'queued', 0, :now, :now, :now)
			ON CONFLICT (highlight_id) WHERE job_type = 'embed_highlight' AND status = 'queued' DO NOTHING
			""", nativeQuery = true)
    int insertEmbedHighlight(long highlightId, Instant now);

    /**
     * 사진 추천 작업을 넣는다(AI 추천 받기). 그 사진의 작업이 이미 있으면 처음 대기로 되돌린다(부분 유일 인덱스
     * {@code ux_processing_jobs_rank}). 시도 번호가 0이 되어 그 전 시도의 늦은 쓰기는 0행이다(ADR 0011)
     */
    @Modifying
    @Query(value = """
			INSERT INTO processing_jobs (job_type, image_id, status, attempts, run_after, created_at, updated_at)
			VALUES ('rank_photo', :imageId, 'queued', 0, :now, :now, :now)
			ON CONFLICT (image_id) WHERE job_type = 'rank_photo'
			DO UPDATE SET status = 'queued', attempts = 0, run_after = :now, locked_until = NULL, last_error = NULL,
			              updated_at = :now
			""", nativeQuery = true)
    int insertRankPhoto(long imageId, Instant now);

    @Modifying(flushAutomatically = true)
    @Query("delete from ProcessingJob j where j.imageId in :imageIds")
    int deleteByImageIds(Collection<Long> imageIds);
}
