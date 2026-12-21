package com.chaekmeokja.auth.infra.security;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.Jwt;

/** P-AUTH-01 경계: 만료 시각과 같은 순간부터 만료(인수 테스트는 HTTP로, 여기서는 검사기만) */
class AccessTokenExpiryTest {

    private static final Instant EXP = Instant.parse("2026-11-02T01:00:00Z");

    private final Jwt token = Jwt.withTokenValue("t")
            .header("alg", "HS256")
            .subject("us_x")
            .expiresAt(EXP)
            .build();

    @Test
    @DisplayName("만료 1초 전은 통과, 딱 만료 시각과 그 뒤는 실패")
    void boundary() {
        assertThat(valid(EXP.minusSeconds(1))).isTrue();
        assertThat(valid(EXP)).isFalse();
        assertThat(valid(EXP.plusSeconds(1))).isFalse();
    }

    @Test
    @DisplayName("만료 시각이 없는 토큰은 받지 않는다")
    void noExpiry() {
        Jwt noExp =
                Jwt.withTokenValue("t").header("alg", "HS256").subject("us_x").build();
        assertThat(JwtConfig.notExpired(Clock.fixed(EXP, ZoneOffset.UTC))
                        .validate(noExp)
                        .hasErrors())
                .isTrue();
    }

    private boolean valid(Instant now) {
        return !JwtConfig.notExpired(Clock.fixed(now, ZoneOffset.UTC))
                .validate(token)
                .hasErrors();
    }
}
