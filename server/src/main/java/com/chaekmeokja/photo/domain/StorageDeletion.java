package com.chaekmeokja.photo.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * 저장소에서 지울 파일 한 줄(STORAGE_DELETIONS). 지우는 쪽 트랜잭션 안에서 넣고, 예약 작업이 저장소에서 지운 뒤 줄을 지운다.
 * 실패하면 시도 횟수와 오류 종류만 남긴다(메시지 전문은 남기지 않는다).
 */
@Entity
@Table(name = "storage_deletions")
public class StorageDeletion {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private String storageKey;

    @Column(nullable = false)
    private int attempts;

    private String lastError;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    protected StorageDeletion() {}

    public static StorageDeletion of(String storageKey, Instant now) {
        StorageDeletion deletion = new StorageDeletion();
        deletion.storageKey = storageKey;
        deletion.createdAt = now;
        return deletion;
    }

    /** 저장소에서 지우지 못했다. 오류 종류(예외 이름)만 남긴다 */
    public void failed(String errorKind) {
        this.attempts++;
        this.lastError = errorKind;
    }

    public Long id() {
        return id;
    }

    public String storageKey() {
        return storageKey;
    }
}
