package com.chaekmeokja.session.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Convert;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Duration;
import java.time.Instant;

/**
 * 독서 세션(READING_SESSIONS). 사용자와 책은 ID 값({@code userId}, {@code bookId})으로만 가리킨다.
 * 행은 {@link SessionRepository#insertIfNoneOpen}으로 넣는다(사용자당 열린 세션 하나, P-SES-01).
 */
@Entity
@Table(name = "reading_sessions")
public class ReadingSession {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private String publicId;

    @Column(nullable = false, updatable = false)
    private Long userId;

    /** 책을 아직 고르지 않은 세션(서랍)이면 {@code null}. {@link #attachBook}으로 한 번만 채운다 */
    private Long bookId;

    /** 스캔(사진만 찍기) 세션인지. 독서 시간을 재지 않아 기록과 책 상세의 세션 목록에서 빠진다. 책 없는 세션은 늘 {@code true} */
    @Column(nullable = false, updatable = false)
    private boolean scan;

    @Convert(converter = SessionStatusConverter.class)
    @Column(nullable = false)
    private SessionStatus status;

    @Column(nullable = false, updatable = false)
    private Instant startedAt;

    private Instant endedAt;

    @Convert(converter = EndedReasonConverter.class)
    private EndedReason endedReason;

    /** 살아 있는(다시 찍기로 바뀌지 않은) 사진 수. 아직 안 올라간 사진도 센다(CAP-01) */
    @Column(nullable = false)
    private int photoCount;

    /** 되짚어 보기를 마친 시각. 사진 없이 끝난 {@code done}이면 {@code null} */
    private Instant reviewCompletedAt;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected ReadingSession() {}

    /**
     * 사용자가 독서를 끝냈다(SES-03). 사진이 있으면 {@code reviewing}, 없으면 {@code done}. 앱이 보낸 시각을 [{@code startedAt}, min({@code now}, {@code startedAt + autoEndAfter})]로
     * 잘라 맞춘다(거절하지 않는다). 이미 끝난 세션이면 아무것도 바꾸지 않는다(멱등).
     *
     * @param requested 앱이 독서 끝을 누른 시각. 없으면 {@code now}
     */
    public void end(Instant requested, Instant now, Duration autoEndAfter) {
        if (status != SessionStatus.OPEN) {
            return;
        }
        Instant latest = now.isBefore(startedAt.plus(autoEndAfter)) ? now : startedAt.plus(autoEndAfter);
        Instant at = requested == null ? now : requested;
        if (at.isAfter(latest)) {
            at = latest;
        }
        if (at.isBefore(startedAt)) {
            at = startedAt;
        }
        this.status = photoCount > 0 ? SessionStatus.REVIEWING : SessionStatus.DONE;
        this.endedAt = at;
        this.endedReason = EndedReason.USER;
        this.updatedAt = now;
    }

    /**
     * 사진 한 장이 이 세션에 들어왔다(CAP-01). 세션 행을 잠근 트랜잭션에서 부른다. 사진 없이 끝난 세션({@code done})에 늦게 온
     * 사진이면 되짚어 보기로 돌린다(CAP-05). 끝난 시각과 이유는 그대로 둔다
     */
    public void addPhoto(Instant now) {
        if (status == SessionStatus.DONE && photoCount == 0) {
            this.status = SessionStatus.REVIEWING;
        }
        this.photoCount++;
        this.updatedAt = now;
    }

    /** 책을 고르지 않은 세션(서랍)인지 */
    public boolean hasBook() {
        return bookId != null;
    }

    /**
     * 서랍의 세션에 책을 붙인다. 세션 행을 잠근 트랜잭션에서, 책이 없고 {@code done}이 아닐 때만 부른다.
     */
    public void attachBook(long bookId, Instant now) {
        if (this.bookId != null) {
            throw new IllegalStateException("이미 책이 있는 세션 " + id);
        }
        this.bookId = bookId;
        this.updatedAt = now;
    }

    /** 되짚어 보기를 마쳤다(REV-12). 세션 행을 잠근 트랜잭션에서 {@code reviewing}일 때만 부른다 */
    public void completeReview(Instant now) {
        this.status = SessionStatus.DONE;
        this.reviewCompletedAt = now;
        this.updatedAt = now;
    }

    /** 스캔(사진만 찍기) 세션인지 */
    public boolean scan() {
        return scan;
    }

    public int photoCount() {
        return photoCount;
    }

    /** 읽은 시간(초, 내림). 열려 있으면 {@code null}(앱이 {@code startedAt}으로 센다) */
    public Long readSeconds() {
        return endedAt == null ? null : Duration.between(startedAt, endedAt).getSeconds();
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

    /** 책을 고르지 않은 세션(서랍)이면 {@code null} */
    public Long bookId() {
        return bookId;
    }

    public SessionStatus status() {
        return status;
    }

    public Instant startedAt() {
        return startedAt;
    }

    /** 되짚어 보기를 마치지 않았으면 {@code null} */
    public Instant reviewCompletedAt() {
        return reviewCompletedAt;
    }

    /** 열려 있으면 {@code null} */
    public Instant endedAt() {
        return endedAt;
    }

    /** 열려 있으면 {@code null} */
    public EndedReason endedReason() {
        return endedReason;
    }
}
