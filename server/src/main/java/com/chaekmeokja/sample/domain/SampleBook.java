package com.chaekmeokja.sample.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * 사용자가 받은 예시 책(SAMPLE_BOOKS). 책·세션·사진은 다른 모듈 것이라 내부 ID 값으로만 가진다.
 */
@Entity
@Table(name = "sample_books")
public class SampleBook {

    @Id
    private Long userId;

    @Column(nullable = false, updatable = false)
    private Long bookId;

    @Column(nullable = false, updatable = false)
    private Long sessionId;

    @Column(nullable = false, updatable = false)
    private Long imageId;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    protected SampleBook() {}

    public static SampleBook of(long userId, long bookId, long sessionId, long imageId, Instant now) {
        SampleBook sample = new SampleBook();
        sample.userId = userId;
        sample.bookId = bookId;
        sample.sessionId = sessionId;
        sample.imageId = imageId;
        sample.createdAt = now;
        return sample;
    }

    public Long userId() {
        return userId;
    }

    public Long bookId() {
        return bookId;
    }

    public Long sessionId() {
        return sessionId;
    }

    public Long imageId() {
        return imageId;
    }
}
