package com.chaekmeokja.review.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

/**
 * 사진 한 장의 임시 저장(REVIEW_DRAFTS). 사진은 ID 값({@code imageId})으로만 가리키고, 사진마다 하나다.
 * {@code selections}·{@code manualTexts}는 JSON 그대로 둔다(읽고 쓰는 것은 application의 몫).
 */
@Entity
@Table(name = "review_drafts")
public class ReviewDraft {

    @Id
    private Long imageId;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(nullable = false)
    private String selections;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(nullable = false)
    private String manualTexts;

    @Column(nullable = false)
    private boolean skipped;

    @Column(nullable = false)
    private Instant updatedAt;

    protected ReviewDraft() {}

    public static ReviewDraft of(long imageId, String selections, String manualTexts, boolean skipped, Instant now) {
        ReviewDraft draft = new ReviewDraft();
        draft.imageId = imageId;
        draft.replace(selections, manualTexts, skipped, now);
        return draft;
    }

    /** 사진 한 장의 선택을 통째로 바꾼다(REV-13) */
    public void replace(String selections, String manualTexts, boolean skipped, Instant now) {
        this.selections = selections;
        this.manualTexts = manualTexts;
        this.skipped = skipped;
        this.updatedAt = now;
    }

    public Long imageId() {
        return imageId;
    }

    public String selections() {
        return selections;
    }

    public String manualTexts() {
        return manualTexts;
    }

    public boolean skipped() {
        return skipped;
    }

    public Instant updatedAt() {
        return updatedAt;
    }
}
