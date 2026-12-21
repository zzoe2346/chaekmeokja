package com.chaekmeokja.photo.application;

import com.chaekmeokja.job.JobQueue;
import com.chaekmeokja.photo.domain.PageImage;
import com.chaekmeokja.photo.domain.PageImageRepository;
import com.chaekmeokja.photo.domain.StorageDeletion;
import com.chaekmeokja.photo.domain.StorageDeletionRepository;
import com.chaekmeokja.session.SessionsDeleting;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 세션을 지울 때 그 세션의 사진을 치운다(LIB-05). 작업 행을 지우고, 원본 키를 지울 목록에 넣고, 사진 행을 지운다.
 * 분석 중이던 작업은 행이 사라졌으므로 워커의 쓰기가 0행이 되어 버려진다(ADR 0011·0012).
 */
@Component
class SessionsDeletingListener {

    private final PageImageRepository images;

    private final StorageDeletionRepository deletions;

    private final JobQueue jobs;

    private final Clock clock;

    SessionsDeletingListener(
            PageImageRepository images, StorageDeletionRepository deletions, JobQueue jobs, Clock clock) {
        this.images = images;
        this.deletions = deletions;
        this.jobs = jobs;
        this.clock = clock;
    }

    @EventListener
    @Transactional
    public void on(SessionsDeleting event) {
        if (event.sessionIds().isEmpty()) {
            return;
        }
        List<PageImage> photos = images.findAllBySessionIdIn(event.sessionIds());
        if (photos.isEmpty()) {
            return;
        }
        Instant now = clock.instant();
        jobs.cancelFor(photos.stream().map(PageImage::id).toList());
        deletions.saveAll(photos.stream()
                .map(p -> StorageDeletion.of(p.storageKey(), now))
                .toList());
        // 다시 찍기의 replaced_by(자기 참조)는 한 문장 안에서 함께 지워지므로 순서를 따지지 않는다
        images.deleteAllBySessions(event.sessionIds());
    }
}
