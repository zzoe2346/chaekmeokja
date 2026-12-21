package com.chaekmeokja.auth.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.time.Instant;
import java.util.HexFormat;

/**
 * 리프레시 토큰(REFRESH_TOKENS). 원문은 앱만 가지고, 서버는 해시만 저장한다.
 * 쓸 때마다 폐기하고 새 토큰을 준다(P-AUTH-01, AUTH-02).
 */
@Entity
@Table(name = "refresh_tokens")
public class RefreshToken {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private Long userId;

    @Column(nullable = false, updatable = false)
    private String tokenHash;

    @Column(nullable = false, updatable = false)
    private Instant expiresAt;

    private Instant revokedAt;

    private RevokeReason revokedReason;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    protected RefreshToken() {}

    public static RefreshToken issue(long userId, String rawToken, Instant now, Duration ttl) {
        RefreshToken t = new RefreshToken();
        t.userId = userId;
        t.tokenHash = hash(rawToken);
        t.expiresAt = now.plus(ttl);
        t.createdAt = now;
        return t;
    }

    /** 저장·조회에 쓰는 SHA-256 16진수 */
    public static String hash(String rawToken) {
        try {
            return HexFormat.of()
                    .formatHex(MessageDigest.getInstance("SHA-256").digest(rawToken.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    public Long id() {
        return id;
    }

    public Long userId() {
        return userId;
    }

    public boolean isRevoked() {
        return revokedAt != null;
    }

    /** 폐기 이유. 살아 있으면 {@code null} */
    public RevokeReason revokedReason() {
        return revokedReason;
    }

    /** 발급 후 딱 유효 기간이 되는 순간부터 만료(P-AUTH-01) */
    public boolean isExpiredAt(Instant now) {
        return !now.isBefore(expiresAt);
    }
}
