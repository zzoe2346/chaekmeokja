package com.chaekmeokja.photo.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.photo.domain.StorageDeletion;
import com.chaekmeokja.photo.domain.StorageDeletionRepository;
import java.util.List;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 저장소 파일 지우기 예약 작업. {@code storage-deletion-interval}마다 {@code SKIP LOCKED}로 최대
 * {@code storage-deletion-batch}줄을 집고, 저장소에서 지우면 줄을 지운다. 실패하면 시도 횟수와 오류 종류만 남기고 다음에 다시 한다.
 * <p>
 * 저장소 DELETE는 없는 키에도 성공이라 두 번 돌아도 같다. 서버가 여러 대여도 {@code SKIP LOCKED}로 나눠 갖는다. 저장소 호출이
 * 트랜잭션 안에 있지만, 지우기는 다시 해도 같아서 받아들인다.
 */
@Component
class StorageDeletionJob {

    private final StorageDeletionRepository deletions;

    private final PhotoStorage storage;

    private final PolicyProperties policies;

    private final TransactionTemplate tx;

    StorageDeletionJob(
            StorageDeletionRepository deletions,
            PhotoStorage storage,
            PolicyProperties policies,
            PlatformTransactionManager transactions) {
        this.deletions = deletions;
        this.storage = storage;
        this.policies = policies;
        this.tx = new TransactionTemplate(transactions);
    }

    @Scheduled(
            fixedDelayString = "${chaekmeokja.policies.storage-deletion-interval}",
            initialDelayString = "${chaekmeokja.policies.storage-deletion-interval}")
    void run() {
        tx.executeWithoutResult(status -> {
            List<StorageDeletion> batch = deletions.lockBatch(policies.storageDeletionBatch());
            for (StorageDeletion deletion : batch) {
                try {
                    storage.delete(deletion.storageKey());
                    deletions.delete(deletion);
                } catch (RuntimeException e) {
                    deletion.failed(e.getClass().getSimpleName());
                }
            }
        });
    }
}
