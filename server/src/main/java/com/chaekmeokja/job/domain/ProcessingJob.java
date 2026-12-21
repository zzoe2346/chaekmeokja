package com.chaekmeokja.job.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * 분석 작업(PROCESSING_JOBS). 서버는 넣고 지우기만 하고({@link ProcessingJobRepository}), 상태·시도 횟수·임대는 워커가 바꾼다
 * (ADR 0011). 사진은 ID 값({@code imageId})으로만 가리킨다.
 */
@Entity
@Table(name = "processing_jobs")
public class ProcessingJob {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private String jobType;

    @Column(nullable = false, updatable = false)
    private Long imageId;

    @Column(nullable = false)
    private String status;

    @Column(nullable = false)
    private int attempts;

    @Column(nullable = false)
    private Instant runAfter;

    private Instant lockedUntil;

    private String lastError;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected ProcessingJob() {}

    public Long id() {
        return id;
    }

    public Long imageId() {
        return imageId;
    }

    public String status() {
        return status;
    }
}
