package com.chaekmeokja.auth.infra.security;

import com.chaekmeokja.auth.application.AccessTokens;
import com.chaekmeokja.auth.infra.AuthProperties;
import com.chaekmeokja.user.UserAccounts;
import com.nimbusds.jose.jwk.source.ImmutableSecret;
import java.time.Clock;
import java.util.Base64;
import javax.crypto.SecretKey;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtIssuerValidator;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.oauth2.jwt.NimbusJwtEncoder;

/**
 * 책먹자 액세스 토큰의 서명·검증. HS256 하나만 받는다. 그래서 서명 없는 토큰({@code alg none}), 다른 키로 서명한 토큰,
 * 애플 identityToken(RS256)은 모두 401이다.
 */
@Configuration(proxyBeanMethods = false)
class JwtConfig {

    @Bean
    JwtEncoder jwtEncoder(AuthProperties properties) {
        return new NimbusJwtEncoder(new ImmutableSecret<>(secretKey(properties)));
    }

    @Bean
    JwtDecoder jwtDecoder(AuthProperties properties, Clock clock, UserAccounts userAccounts) {
        NimbusJwtDecoder decoder = NimbusJwtDecoder.withSecretKey(secretKey(properties))
                .macAlgorithm(MacAlgorithm.HS256)
                .build();
        decoder.setJwtValidator(new DelegatingOAuth2TokenValidator<>(
                new JwtIssuerValidator(AccessTokens.ISSUER), notExpired(clock), activeAccount(userAccounts)));
        return decoder;
    }

    /**
     * 발급 후 딱 유효 기간이 되는 순간부터 만료(P-AUTH-01). Spring 기본 검사기({@code JwtTimestampValidator})는 60초 여유를
     * 두고 만료 시각과 같은 순간도 통과시켜서 쓰지 않는다. 우리가 발급하고 우리가 검증하니 시계 차이가 없다.
     */
    static OAuth2TokenValidator<Jwt> notExpired(Clock clock) {
        return jwt -> jwt.getExpiresAt() != null && clock.instant().isBefore(jwt.getExpiresAt())
                ? OAuth2TokenValidatorResult.success()
                : OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token", "만료된 토큰", null));
    }

    /**
     * 서명·만료가 맞아도, 지운 계정(또는 없는 계정)의 토큰이면 401이다(SET-05, P-DATA-01). 만료까지 두면 기능 모듈마다 지운 계정을
     * 거르는 것을 잊을 수 있어 여기 한 곳에서 본다. 검사기는 서명을 확인한 뒤에 돌므로 DB에는 우리가 서명한 토큰만 묻는다(요청마다 유일 인덱스 조회 한 번).
     */
    static OAuth2TokenValidator<Jwt> activeAccount(UserAccounts userAccounts) {
        return jwt -> jwt.getSubject() != null && userAccounts.isActive(jwt.getSubject())
                ? OAuth2TokenValidatorResult.success()
                : OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token", "없거나 지운 계정", null));
    }

    private static SecretKey secretKey(AuthProperties properties) {
        byte[] raw = Base64.getDecoder().decode(properties.jwtSecret());
        if (raw.length < 32) {
            throw new IllegalStateException("chaekmeokja.auth.jwt-secret은 base64로 32바이트 이상이어야 한다(HS256)");
        }
        return new SecretKeySpec(raw, "HmacSHA256");
    }
}
