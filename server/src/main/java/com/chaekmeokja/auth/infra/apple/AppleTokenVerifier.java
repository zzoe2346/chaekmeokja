package com.chaekmeokja.auth.infra.apple;

import com.chaekmeokja.auth.application.ProviderCredentials;
import com.chaekmeokja.auth.application.ProviderTokenVerifier;
import com.chaekmeokja.auth.application.VerifiedIdentity;
import com.chaekmeokja.auth.infra.AuthProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Duration;
import java.util.HexFormat;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.jose.jws.SignatureAlgorithm;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtAudienceValidator;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.security.oauth2.jwt.JwtIssuerValidator;
import org.springframework.security.oauth2.jwt.JwtTimestampValidator;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestTemplate;

/**
 * 애플 로그인 검증(AUTH-01). ① identityToken: 애플 공개키(JWKS)로 서명, 발급자, 대상(우리 앱), 만료, nonce
 * ② authorizationCode를 애플 토큰 API로 바로 교환해 리프레시 토큰을 받는다(코드는 5분 안에 한 번만 쓸 수 있다, D01).
 * 교환 응답의 id_token도 같은 방법으로 검증해, 코드의 주인이 identityToken의 주인과 같은지 본다(다른 사람의 코드를 섞어 보내면
 * 그 사람의 애플 토큰이 저장돼 계정 삭제 때 해지하지 못한다). 하나라도 실패하면 401 PROVIDER_TOKEN_INVALID이고 계정을 만들지 않는다
 * (검토표 해석 4).
 */
@Component
class AppleTokenVerifier implements ProviderTokenVerifier {

    static final String ISSUER = "https://appleid.apple.com";

    private static final Logger log = LoggerFactory.getLogger(AppleTokenVerifier.class);

    /** 애플 서버와 우리 서버의 시계 차이를 봐준다. 책먹자 토큰과 달리 남의 시계라서 둔다 */
    private static final Duration CLOCK_SKEW = Duration.ofSeconds(60);

    /** 공개키(JWKS) 조회. 애플이 느려도 로그인 요청이 오래 묶이지 않게 */
    private static final Duration TIMEOUT = Duration.ofSeconds(5);

    private final NimbusJwtDecoder decoder;

    private final AppleTokenClient tokenClient;

    AppleTokenVerifier(AuthProperties properties, AppleTokenClient tokenClient, Clock clock) {
        this.tokenClient = tokenClient;
        SimpleClientHttpRequestFactory jwksTimeouts = new SimpleClientHttpRequestFactory();
        jwksTimeouts.setConnectTimeout(TIMEOUT);
        jwksTimeouts.setReadTimeout(TIMEOUT);
        this.decoder = NimbusJwtDecoder.withJwkSetUri(properties.apple().jwksUri())
                .jwsAlgorithm(SignatureAlgorithm.RS256)
                .restOperations(new RestTemplate(jwksTimeouts))
                .build();
        JwtTimestampValidator timestamps = new JwtTimestampValidator(CLOCK_SKEW);
        timestamps.setClock(clock);
        String clientId =
                properties.apple().clientId() == null ? "" : properties.apple().clientId();
        decoder.setJwtValidator(new DelegatingOAuth2TokenValidator<>(
                timestamps, new JwtIssuerValidator(ISSUER), new JwtAudienceValidator(clientId)));
    }

    @Override
    public String provider() {
        return "apple";
    }

    @Override
    public VerifiedIdentity verify(ProviderCredentials credentials) {
        if (credentials.authorizationCode() == null
                || credentials.authorizationCode().isBlank()) {
            throw new BusinessException(
                    ErrorCode.VALIDATION_FAILED,
                    Map.of("fields", Map.of("authorizationCode", "애플 로그인에는 authorizationCode가 필요해요")));
        }
        Jwt identityToken = decode(credentials.token());
        if (!nonceMatches(identityToken, credentials.nonce())) {
            log.info("애플 identityToken의 nonce가 맞지 않음");
            throw new BusinessException(ErrorCode.PROVIDER_TOKEN_INVALID);
        }
        AppleTokenClient.TokenResponse exchanged = tokenClient.exchange(credentials.authorizationCode());
        if (!identityToken.getSubject().equals(decode(exchanged.id_token()).getSubject())) {
            log.info("애플 코드의 주인이 identityToken의 주인과 다름");
            throw new BusinessException(ErrorCode.PROVIDER_TOKEN_INVALID);
        }
        return new VerifiedIdentity(
                provider(),
                identityToken.getSubject(),
                identityToken.getClaimAsString("email"),
                exchanged.refresh_token());
    }

    private Jwt decode(String token) {
        try {
            return decoder.decode(token);
        } catch (JwtException e) {
            // 토큰 내용(이메일 등)이 실릴 수 있어 메시지를 남기지 않는다
            log.info("애플 identityToken 검증 실패: {}", e.getClass().getSimpleName());
            throw new BusinessException(ErrorCode.PROVIDER_TOKEN_INVALID);
        }
    }

    /** 앱은 원래 nonce를 보내고, 애플은 그 SHA-256 16진수를 토큰에 넣는다(검토표 해석 3) */
    private static boolean nonceMatches(Jwt identityToken, String rawNonce) {
        String signed = identityToken.getClaimAsString("nonce");
        if (rawNonce == null || signed == null) {
            return false;
        }
        return MessageDigest.isEqual(
                sha256Hex(rawNonce).getBytes(StandardCharsets.US_ASCII), signed.getBytes(StandardCharsets.US_ASCII));
    }

    private static String sha256Hex(String value) {
        try {
            return HexFormat.of()
                    .formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
