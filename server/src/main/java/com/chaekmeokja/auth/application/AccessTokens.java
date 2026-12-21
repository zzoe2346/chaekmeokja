package com.chaekmeokja.auth.application;

import com.chaekmeokja.common.config.PolicyProperties;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwsHeader;
import org.springframework.security.oauth2.jwt.JwtClaimsSet;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoderParameters;
import org.springframework.stereotype.Component;

/**
 * 책먹자 액세스 토큰(JWT HS256). sub는 공개 사용자 ID(us_…)다. 내부 ID는 토큰에 싣지 않는다(토큰 본문은 누구나 읽을 수 있다).
 * 검증은 보안 설정의 {@code JwtDecoder}가 한다.
 */
@Component
public class AccessTokens {

    /** 우리가 발급한 토큰만 받으려고 발급자를 넣고 검증한다 */
    public static final String ISSUER = "chaekmeokja";

    private final JwtEncoder encoder;

    private final Clock clock;

    private final Duration ttl;

    AccessTokens(JwtEncoder encoder, Clock clock, PolicyProperties policies) {
        this.encoder = encoder;
        this.clock = clock;
        this.ttl = policies.accessTokenTtl();
    }

    public String issue(String userPublicId) {
        Instant now = clock.instant();
        JwtClaimsSet claims = JwtClaimsSet.builder()
                .issuer(ISSUER)
                .subject(userPublicId)
                .issuedAt(now)
                .expiresAt(now.plus(ttl))
                .build();
        return encoder.encode(JwtEncoderParameters.from(
                        JwsHeader.with(MacAlgorithm.HS256).build(), claims))
                .getTokenValue();
    }

    /** 응답의 {@code expiresIn}(초) */
    public long expiresInSeconds() {
        return ttl.toSeconds();
    }
}
