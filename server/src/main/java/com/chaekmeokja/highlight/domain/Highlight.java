package com.chaekmeokja.highlight.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * 내 문장(HIGHLIGHTS). 사용자·세션·사진은 ID 값으로만 가리킨다. 되짚어 보기 완료가 만든다(REV-12).
 */
@Entity
@Table(name = "highlights")
public class Highlight {

    /** 직접 입력한 문장의 {@code mark_type}. 원문이 따로 없다 */
    public static final String MANUAL = "manual";

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private String publicId;

    @Column(nullable = false, updatable = false)
    private Long userId;

    @Column(nullable = false, updatable = false)
    private Long sessionId;

    @Column(nullable = false, updatable = false)
    private Long imageId;

    /** 세션의 책. 목록을 책으로 거르고 책 지우기가 함께 지운다 */
    @Column(nullable = false, updatable = false)
    private Long bookId;

    @Column(updatable = false)
    private Integer sentenceStartIdx;

    @Column(updatable = false)
    private Integer sentenceEndIdx;

    @Column(nullable = false, updatable = false)
    private int sentenceCount;

    @Column(nullable = false, updatable = false)
    private String text;

    /** MY-05가 쓴다. 있으면 보여 줄 글이다 */
    @Column(insertable = false, updatable = false)
    private String editedText;

    /** {@code manual}·{@code ai}, 고치지 않았으면 {@code null}(MY-05) */
    @Column(insertable = false, updatable = false)
    private String editMethod;

    @Column(nullable = false, updatable = false)
    private String markType;

    @Column(nullable = false, updatable = false)
    private String detectedBy;

    @Column(nullable = false)
    private String reviewStatus;

    /** MY-05 지우기가 {@link HighlightRepository#markDeleted}로 쓴다 */
    @Column(insertable = false, updatable = false)
    private Instant deletedAt;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected Highlight() {}

    public static Highlight create(
            String publicId,
            long userId,
            long sessionId,
            long imageId,
            long bookId,
            Integer start,
            Integer end,
            int sentenceCount,
            String text,
            String markType,
            String detectedBy,
            String reviewStatus,
            Instant now) {
        Highlight h = new Highlight();
        h.publicId = publicId;
        h.userId = userId;
        h.sessionId = sessionId;
        h.imageId = imageId;
        h.bookId = bookId;
        h.sentenceStartIdx = start;
        h.sentenceEndIdx = end;
        h.sentenceCount = sentenceCount;
        h.text = text;
        h.markType = markType;
        h.detectedBy = detectedBy;
        h.reviewStatus = reviewStatus;
        h.createdAt = now;
        h.updatedAt = now;
        return h;
    }

    /** 지운 문장이면 참(MY-05) */
    public boolean deleted() {
        return deletedAt != null;
    }

    public Long id() {
        return id;
    }

    public String publicId() {
        return publicId;
    }

    public long sessionId() {
        return sessionId;
    }

    public long imageId() {
        return imageId;
    }

    public long userId() {
        return userId;
    }

    public long bookId() {
        return bookId;
    }

    /** 뽑은 글(원문) */
    public String text() {
        return text;
    }

    public String editMethod() {
        return editMethod;
    }

    public String markType() {
        return markType;
    }

    public Integer sentenceStartIdx() {
        return sentenceStartIdx;
    }

    public Integer sentenceEndIdx() {
        return sentenceEndIdx;
    }

    public Instant createdAt() {
        return createdAt;
    }

    /** 보여 줄 글: 고친 글이 있으면 그것 */
    public String shownText() {
        return editedText != null ? editedText : text;
    }

    public int sentenceCount() {
        return sentenceCount;
    }

    public String reviewStatus() {
        return reviewStatus;
    }
}
