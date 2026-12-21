package com.chaekmeokja.job;

import java.util.Collection;

/**
 * 분석 작업 큐(PROCESSING_JOBS, ADR 0004·0011). 다른 모듈은 이 인터페이스로 작업을 넣고 지운다. 가져가기와 결과 쓰기는 워커가 한다.
 * 모두 부른 쪽의 트랜잭션에 함께 묶인다. 사진은 내부 ID({@code page_images.id})로 가리킨다.
 */
public interface JobQueue {

    /**
     * 그 사진의 {@code analyze_photo} 작업을 넣는다({@code queued}, {@code attempts = 0}, {@code run_after = 지금}).
     * 이미 있으면 아무것도 하지 않는다(부분 유일 인덱스, 사진당 하나).
     */
    void enqueueAnalyzePhoto(long imageId);

    /**
     * 그 문장의 {@code embed_highlight} 작업을 넣는다({@code queued}, {@code attempts = 0}, {@code run_after = 지금}). 그 문장에 이미
     * {@code queued} 작업이 있으면 아무것도 하지 않는다(부분 유일 인덱스, 문장당 기다리는 작업 하나). 문장은 내부 ID({@code highlights.id})
     */
    void enqueueEmbedHighlight(long highlightId);

    /**
     * 그 사진의 {@code rank_photo} 작업(AI 추천 순위)을 넣는다({@code queued}, {@code attempts = 0}, {@code run_after = 지금}).
     * 이미 있으면 처음 대기로 되돌린다(사진당 하나).
     */
    void enqueueRankPhoto(long imageId);

    /** 그 사진들의 작업을 모두 지운다. 분석 중이었으면 워커의 쓰기가 0행으로 버려진다(ADR 0011) */
    void cancelFor(Collection<Long> imageIds);
}
