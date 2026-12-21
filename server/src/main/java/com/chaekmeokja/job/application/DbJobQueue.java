package com.chaekmeokja.job.application;

import com.chaekmeokja.job.JobQueue;
import com.chaekmeokja.job.domain.ProcessingJobRepository;
import java.time.Clock;
import java.util.Collection;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/** PostgreSQL 표 하나로 된 작업 큐(ADR 0004). 부른 쪽 트랜잭션 안에서만 쓴다 */
@Service
class DbJobQueue implements JobQueue {

    private final ProcessingJobRepository jobs;

    private final Clock clock;

    DbJobQueue(ProcessingJobRepository jobs, Clock clock) {
        this.jobs = jobs;
        this.clock = clock;
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void enqueueAnalyzePhoto(long imageId) {
        jobs.insertAnalyzePhoto(imageId, clock.instant());
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void enqueueEmbedHighlight(long highlightId) {
        jobs.insertEmbedHighlight(highlightId, clock.instant());
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void enqueueRankPhoto(long imageId) {
        jobs.insertRankPhoto(imageId, clock.instant());
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void cancelFor(Collection<Long> imageIds) {
        if (!imageIds.isEmpty()) {
            jobs.deleteByImageIds(imageIds);
        }
    }
}
