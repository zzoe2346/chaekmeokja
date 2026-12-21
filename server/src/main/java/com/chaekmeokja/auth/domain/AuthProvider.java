package com.chaekmeokja.auth.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * 계정에 연결한 로그인 공급자(AUTH_PROVIDERS). 계정은 {@code (provider, providerUserId)}로 찾는다(P-AUTH-02).
 * 계정(users)은 user 모듈 것이라 연관관계 없이 ID 값으로만 가진다.
 */
@Entity
@Table(name = "auth_providers")
public class AuthProvider {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private Long userId;

    @Column(nullable = false, updatable = false)
    private String provider;

    @Column(nullable = false, updatable = false)
    private String providerUserId;

    /** 암호화한 애플 리프레시 토큰(D01). 애플이 아니면 {@code null} */
    private String appleRefreshToken;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected AuthProvider() {}

    public static AuthProvider link(
            long userId, String provider, String providerUserId, String encryptedAppleRefreshToken, Instant now) {
        AuthProvider p = new AuthProvider();
        p.userId = userId;
        p.provider = provider;
        p.providerUserId = providerUserId;
        p.appleRefreshToken = encryptedAppleRefreshToken;
        p.createdAt = now;
        p.updatedAt = now;
        return p;
    }

    /** 다시 로그인하며 애플이 새 리프레시 토큰을 줬다. 계정 삭제 때 해지할 토큰은 가장 최근 것이다 */
    public void replaceAppleRefreshToken(String encrypted, Instant now) {
        if (encrypted != null) {
            this.appleRefreshToken = encrypted;
            this.updatedAt = now;
        }
    }

    public Long userId() {
        return userId;
    }

    public String provider() {
        return provider;
    }

    /** 암호화한 애플 리프레시 토큰. 애플이 아니거나 받지 못했으면 {@code null} */
    public String appleRefreshToken() {
        return appleRefreshToken;
    }
}
