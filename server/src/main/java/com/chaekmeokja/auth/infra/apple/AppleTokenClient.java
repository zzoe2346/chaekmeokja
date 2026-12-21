package com.chaekmeokja.auth.infra.apple;

import com.chaekmeokja.auth.application.AppleTokenRevoker;
import com.chaekmeokja.auth.infra.AuthProperties;
import com.chaekmeokja.common.crypto.EcPrivateKeys;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.net.http.HttpClient;
import java.security.GeneralSecurityException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * 애플 토큰 API({@code POST /auth/token})로 authorizationCode를 리프레시 토큰으로 바꾸고, 계정 삭제 때
 * {@code POST /auth/revoke}로 그 토큰을 해지한다.
 * client_secret은 애플 규칙대로 .p8 키로 서명한 ES256 JWT다(iss = team-id, sub = client-id, aud = 애플, 5분 유효).
 */
@Component
class AppleTokenClient implements AppleTokenRevoker {

    private static final Logger log = LoggerFactory.getLogger(AppleTokenClient.class);

    private static final Duration CLIENT_SECRET_TTL = Duration.ofMinutes(5);

    private static final Duration TIMEOUT = Duration.ofSeconds(5);

    private final AuthProperties.Apple apple;

    private final Clock clock;

    private final RestClient http;

    AppleTokenClient(AuthProperties properties, Clock clock) {
        this.apple = properties.apple();
        this.clock = clock;
        JdkClientHttpRequestFactory requestFactory = new JdkClientHttpRequestFactory(
                HttpClient.newBuilder().connectTimeout(TIMEOUT).build());
        requestFactory.setReadTimeout(TIMEOUT);
        this.http = RestClient.builder().requestFactory(requestFactory).build();
    }

    /**
     * @return 애플 응답의 리프레시 토큰(원문)과 id_token. 교환이 실패하면 401 PROVIDER_TOKEN_INVALID
     */
    TokenResponse exchange(String authorizationCode) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("grant_type", "authorization_code");
        form.add("client_id", apple.clientId());
        form.add("client_secret", clientSecret());
        form.add("code", authorizationCode);
        try {
            TokenResponse response = http.post()
                    .uri(apple.tokenUri())
                    .contentType(MediaType.APPLICATION_FORM_URLENCODED)
                    .body(form)
                    .retrieve()
                    .body(TokenResponse.class);
            if (response == null || isBlank(response.refresh_token()) || isBlank(response.id_token())) {
                throw new BusinessException(ErrorCode.PROVIDER_TOKEN_INVALID);
            }
            return response;
        } catch (RestClientException e) {
            // 응답 본문에 토큰이 있을 수 있어 예외 종류만 남긴다
            log.info("애플 코드 교환 실패: {}", e.getClass().getSimpleName());
            throw new BusinessException(ErrorCode.PROVIDER_TOKEN_INVALID);
        }
    }

    /** 애플은 성공하면 200(본문 없음). 그 밖의 상태와 연결 실패는 {@link RestClientException}으로 올라간다 */
    @Override
    public void revoke(String refreshToken) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("client_id", apple.clientId());
        form.add("client_secret", clientSecret());
        form.add("token", refreshToken);
        form.add("token_type_hint", "refresh_token");
        http.post()
                .uri(apple.revokeUri())
                .contentType(MediaType.APPLICATION_FORM_URLENCODED)
                .body(form)
                .retrieve()
                .toBodilessEntity();
    }

    private String clientSecret() {
        if (isBlank(apple.privateKey())
                || isBlank(apple.keyId())
                || isBlank(apple.teamId())
                || isBlank(apple.clientId())) {
            log.warn("애플 로그인 설정(chaekmeokja.auth.apple.*)이 비어 있어 client_secret을 만들 수 없다(코드 교환·토큰 해지)");
            throw new BusinessException(ErrorCode.PROVIDER_TOKEN_INVALID);
        }
        Instant now = clock.instant();
        JWTClaimsSet claims = new JWTClaimsSet.Builder()
                .issuer(apple.teamId())
                .subject(apple.clientId())
                .audience(AppleTokenVerifier.ISSUER)
                .issueTime(Date.from(now))
                .expirationTime(Date.from(now.plus(CLIENT_SECRET_TTL)))
                .build();
        SignedJWT jwt = new SignedJWT(
                new JWSHeader.Builder(JWSAlgorithm.ES256).keyID(apple.keyId()).build(), claims);
        try {
            jwt.sign(new ECDSASigner(EcPrivateKeys.fromPem(apple.privateKey())));
        } catch (JOSEException | GeneralSecurityException e) {
            throw new IllegalStateException("애플 client_secret을 서명하지 못했다", e);
        }
        return jwt.serialize();
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }

    /**
     * 애플 응답에서 쓰는 칸만. 이름은 애플 응답(snake_case) 그대로.
     *
     * @param id_token 이 코드의 주인. 로그인한 identityToken과 같은 사람인지 확인한다
     */
    record TokenResponse(String refresh_token, String id_token) {}
}
