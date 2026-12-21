package com.chaekmeokja.user.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalTime;
import java.time.ZoneId;

/**
 * 계정(USERS). 로그인 공급자는 auth 모듈의 auth_providers에 있고, 여기서는 ID 값으로도 참조하지 않는다.
 */
@Entity
@Table(name = "users")
public class User {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private String publicId;

    private String email;

    private boolean notificationAsked;

    private boolean reviewEnabled;

    private LocalTime reviewNotifyAt;

    private String timeZone;

    private boolean hidePreview;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    private Instant deletedAt;

    protected User() {}

    /**
     * 첫 로그인으로 만드는 계정. 알림은 꺼진 채로 시작하고(D04), 알림 시각과 시간대는 설정의 처음 값으로 채운다.
     */
    public static User register(String publicId, String email, LocalTime reviewNotifyAt, ZoneId timeZone, Instant now) {
        User user = new User();
        user.publicId = publicId;
        user.email = email;
        user.reviewEnabled = false;
        user.reviewNotifyAt = reviewNotifyAt;
        user.timeZone = timeZone.getId();
        user.createdAt = now;
        user.updatedAt = now;
        return user;
    }

    /**
     * 알림 설정을 바꾼다({@code PATCH /me/settings}). {@code null}인 칸은 그대로 둔다. 값이 맞는지는 부르는 쪽이 확인한다.
     * 시간대를 바꿔도 알림 시각(현지 시각)은 그대로다.
     */
    public void changeSettings(
            Boolean reviewEnabled,
            LocalTime reviewNotifyAt,
            ZoneId timeZone,
            Boolean hidePreview,
            Boolean notificationAsked,
            Instant now) {
        if (reviewEnabled == null
                && reviewNotifyAt == null
                && timeZone == null
                && hidePreview == null
                && notificationAsked == null) {
            return;
        }
        if (reviewEnabled != null) {
            this.reviewEnabled = reviewEnabled;
        }
        if (reviewNotifyAt != null) {
            this.reviewNotifyAt = reviewNotifyAt;
        }
        if (timeZone != null) {
            this.timeZone = timeZone.getId();
        }
        if (hidePreview != null) {
            this.hidePreview = hidePreview;
        }
        if (notificationAsked != null) {
            this.notificationAsked = notificationAsked;
        }
        this.updatedAt = now;
    }

    /**
     * 손님 계정에 공급자를 붙일 때 공급자가 준 이메일을 넣는다. 이미 이메일이 있으면 그대로 둔다.
     */
    public void attachEmail(String email, Instant now) {
        if (this.email != null || email == null) {
            return;
        }
        this.email = email;
        this.updatedAt = now;
    }

    /**
     * 계정 삭제(SET-05). 이메일을 지우고 지운 시각을 찍는다. 행은 남는다(데이터를 가진 모듈이 이 시각으로 찾아 완전 삭제한다).
     */
    public void markDeleted(Instant now) {
        this.email = null;
        this.deletedAt = now;
        this.updatedAt = now;
    }

    public Long id() {
        return id;
    }

    public String publicId() {
        return publicId;
    }

    /** 가린 이메일. 이메일이 없으면 {@code null} */
    public String emailMasked() {
        return EmailMask.mask(email);
    }

    public boolean notificationAsked() {
        return notificationAsked;
    }

    public boolean reviewEnabled() {
        return reviewEnabled;
    }

    public LocalTime reviewNotifyAt() {
        return reviewNotifyAt;
    }

    public String timeZone() {
        return timeZone;
    }

    public boolean hidePreview() {
        return hidePreview;
    }
}
