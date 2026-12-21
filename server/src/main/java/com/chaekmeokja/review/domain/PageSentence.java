package com.chaekmeokja.review.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import org.hibernate.annotations.Immutable;

/**
 * 페이지 문장(PAGE_SENTENCES). 워커가 쓰고 서버는 읽기만 한다(ADR 0012). 사진은 ID 값({@code imageId})으로만 가리킨다.
 */
@Entity
@Immutable
@Table(name = "page_sentences")
public class PageSentence {

    @Id
    private Long id;

    @Column(nullable = false)
    private Long imageId;

    @Column(nullable = false)
    private int idx;

    @Column(nullable = false)
    private String rawText;

    private Integer llmRank;

    private String markType;

    private Integer markGroup;

    private String markDetectedBy;

    @Column(nullable = false)
    private Instant createdAt;

    protected PageSentence() {}

    public Long imageId() {
        return imageId;
    }

    public int idx() {
        return idx;
    }

    public String rawText() {
        return rawText;
    }

    /** 추천 순위(1이 먼저). 없으면 {@code null} */
    public Integer llmRank() {
        return llmRank;
    }

    /** {@code highlighter}·{@code underline}. 표시가 없으면 {@code null} */
    public String markType() {
        return markType;
    }

    /** 같은 표시 묶음. 표시가 없으면 {@code null} */
    public Integer markGroup() {
        return markGroup;
    }

    /** {@code opencv}·{@code llm}. 표시가 없으면 {@code null} */
    public String markDetectedBy() {
        return markDetectedBy;
    }
}
