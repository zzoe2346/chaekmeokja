package com.chaekmeokja.reminder.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalDate;

/**
 * 사용자의 하루 복습 한 행(REVIEWS). 되짚어 보기(review 모듈)와 다른 것이다. 행은 {@link DailyReviewRepository#insertIfAbsent}로만
 * 만든다(같은 날 하나). 문장 글은 두지 않는다.
 */
@Entity
@Table(name = "reviews")
public class DailyReview {

    public static final String PENDING = "pending";

    public static final String SENT = "sent";

    public static final String NO_DEVICE = "no_device";

    public static final String FAILED = "failed";

    @Id
    private Long id;

    @Column(nullable = false, updatable = false)
    private String publicId;

    @Column(nullable = false, updatable = false)
    private Long userId;

    /** null이면 그날은 복습이 없다 */
    private Long highlightId;

    @Column(nullable = false, updatable = false)
    private LocalDate reviewDate;

    @Column(nullable = false)
    private String pushStatus;

    private int pushAttempts;

    private Instant pushClaimedAt;

    private Instant pushSentAt;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected DailyReview() {}

    public Long id() {
        return id;
    }

    public String publicId() {
        return publicId;
    }

    public long userId() {
        return userId;
    }

    /** 그날 문장의 내부 ID. 없으면 {@code null} */
    public Long highlightId() {
        return highlightId;
    }

    public LocalDate reviewDate() {
        return reviewDate;
    }

    public String pushStatus() {
        return pushStatus;
    }

    public int pushAttempts() {
        return pushAttempts;
    }
}
