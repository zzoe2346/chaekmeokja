package com.chaekmeokja.user.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * 푸시를 받을 기기(DEVICES). ID는 앱이 처음 설치 때 만든 UUID다. 등록은 {@link DeviceRepository#upsert}로만 한다
 * (같은 기기의 동시 등록, 계정을 바꿔 로그인한 폰). reminder가 푸시를 보낼 때는 user가 공개한 인터페이스로 읽게 한다(이 엔티티를 직접 쓰지 않는다).
 */
@Entity
@Table(name = "devices")
public class Device {

    @Id
    private String id;

    @Column(nullable = false)
    private Long userId;

    @Column(nullable = false)
    private String platform;

    @Column(nullable = false)
    private String pushToken;

    @Column(nullable = false)
    private String appVersion;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected Device() {}

    public String id() {
        return id;
    }

    public Long userId() {
        return userId;
    }

    public String pushToken() {
        return pushToken;
    }
}
