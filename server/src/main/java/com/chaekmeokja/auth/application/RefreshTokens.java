package com.chaekmeokja.auth.application;

import com.chaekmeokja.auth.domain.RefreshToken;
import com.chaekmeokja.auth.domain.RefreshTokenRepository;
import com.chaekmeokja.common.config.PolicyProperties;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.util.Base64;
import org.springframework.stereotype.Component;

/**
 * 리프레시 토큰 발급. 원문은 {@code rt_} + 임의 32바이트(base64url)이고, DB에는 해시만 남는다.
 * 부르는 쪽 트랜잭션 안에서 쓴다.
 */
@Component
class RefreshTokens {

    private static final String PREFIX = "rt_";

    private final SecureRandom random = new SecureRandom();

    private final RefreshTokenRepository tokens;

    private final Clock clock;

    private final Duration ttl;

    RefreshTokens(RefreshTokenRepository tokens, Clock clock, PolicyProperties policies) {
        this.tokens = tokens;
        this.clock = clock;
        this.ttl = policies.refreshTokenTtl();
    }

    /** 새 토큰을 저장하고 원문을 돌려준다. 원문은 이때 한 번만 알 수 있다 */
    String issue(long userId) {
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String raw = PREFIX + Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        tokens.save(RefreshToken.issue(userId, raw, clock.instant(), ttl));
        return raw;
    }
}
