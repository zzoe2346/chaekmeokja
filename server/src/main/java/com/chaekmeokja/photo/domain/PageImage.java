package com.chaekmeokja.photo.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Convert;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

/**
 * 책 페이지 사진(PAGE_IMAGES). 사용자와 세션은 ID 값({@code userId}, {@code sessionId})으로만 가리킨다.
 * 원본 파일은 저장소의 {@code storageKey}에 있고, 앱이 업로드 주소로 직접 올린다.
 */
@Entity
@Table(name = "page_images")
public class PageImage {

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
    private int shotOrder;

    private Integer pageNumber;

    @Convert(converter = PhotoStatusConverter.class)
    @Column(nullable = false)
    private PhotoStatus status;

    @Column(nullable = false, updatable = false)
    private String storageKey;

    @Column(nullable = false, updatable = false)
    private String contentType;

    @Column(nullable = false, updatable = false)
    private long byteSize;

    @Column(updatable = false)
    private Double blurScore;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(updatable = false)
    private String clientOcr;

    private Long replacedBy;

    @Column(nullable = false, updatable = false)
    private String idempotencyKey;

    @Column(nullable = false, updatable = false)
    private String requestHash;

    private Instant uploadedAt;

    /**
     * 추천 상태({@code none}·{@code pending}·{@code done}). {@code pending}은 {@link PageImageRepository#markRankPending}이,
     * {@code done}은 워커가 쓴다. 엔티티로는 쓰지 않는다(넣을 때는 DB 기본값 {@code none})
     */
    @Column(insertable = false, updatable = false)
    private String rankStatus;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected PageImage() {}

    /** 막 등록한 사진({@code registered}). 파일은 아직 저장소에 없다 */
    public static PageImage register(
            String publicId,
            long userId,
            long sessionId,
            int shotOrder,
            Integer pageNumber,
            String contentType,
            long byteSize,
            Double blurScore,
            String clientOcr,
            String idempotencyKey,
            String requestHash,
            Instant now) {
        PageImage image = new PageImage();
        image.publicId = publicId;
        image.userId = userId;
        image.sessionId = sessionId;
        image.shotOrder = shotOrder;
        image.pageNumber = pageNumber;
        image.status = PhotoStatus.REGISTERED;
        image.storageKey = storageKeyOf(publicId);
        image.contentType = contentType;
        image.byteSize = byteSize;
        image.blurScore = blurScore;
        image.clientOcr = clientOcr;
        image.idempotencyKey = idempotencyKey;
        image.requestHash = requestHash;
        image.createdAt = now;
        image.updatedAt = now;
        return image;
    }

    /** 원본이 저장소에 올라갔다(CAP-04). 분석 작업과 같은 트랜잭션에서 부른다 */
    public void markQueued(Instant now) {
        this.status = PhotoStatus.QUEUED;
        this.uploadedAt = now;
        this.updatedAt = now;
    }

    /**
     * 다시 찍기로 이 사진이 바뀐다(REV-08). 새 사진을 넣기 전에 불러, 같은 자리의 살아 있는 사진이 하나로 남게 한다
     * (부분 유일 인덱스). 새 사진을 넣은 뒤 {@link #replacedBy}로 잇는다
     */
    public void markReplaced(Instant now) {
        this.status = PhotoStatus.REPLACED;
        this.updatedAt = now;
    }

    /** 이 사진을 바꾼 새 사진(내부 ID) */
    public void replacedBy(long newImageId) {
        this.replacedBy = newImageId;
    }

    /** 쪽수를 고치거나({@code null}이면) 지운다(CAP-06) */
    public void changePageNumber(Integer pageNumber, Instant now) {
        this.pageNumber = pageNumber;
        this.updatedAt = now;
    }

    /** 원본 파일의 저장소 키 */
    public static String storageKeyOf(String publicId) {
        return "photos/" + publicId + ".jpg";
    }

    public Long id() {
        return id;
    }

    public String publicId() {
        return publicId;
    }

    public Long userId() {
        return userId;
    }

    public Long sessionId() {
        return sessionId;
    }

    public int shotOrder() {
        return shotOrder;
    }

    /** 없으면 {@code null} */
    public Integer pageNumber() {
        return pageNumber;
    }

    public PhotoStatus status() {
        return status;
    }

    /** 추천 상태({@code none}·{@code pending}·{@code done}) */
    public String rankStatus() {
        return rankStatus == null ? "none" : rankStatus;
    }

    public String storageKey() {
        return storageKey;
    }

    public String contentType() {
        return contentType;
    }

    public long byteSize() {
        return byteSize;
    }

    public String requestHash() {
        return requestHash;
    }
}
