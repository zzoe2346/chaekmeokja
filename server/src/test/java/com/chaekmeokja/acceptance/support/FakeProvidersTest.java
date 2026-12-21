package com.chaekmeokja.acceptance.support;

import static org.assertj.core.api.Assertions.assertThat;

import java.math.BigInteger;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.KeyFactory;
import java.security.PrivateKey;
import java.security.PublicKey;
import java.security.Signature;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.RSAPublicKeySpec;
import java.util.Base64;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 가짜 공급자가 실제 공급자처럼 답하는지 서버 없이 확인한다. 인수 테스트가 잠기면 가짜도 함께 잠기므로,
 * 구현이 "정상 토큰"을 거절했을 때 가짜가 아니라 구현을 의심할 수 있게 해 둔다.
 */
class FakeProvidersTest {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final FakeProviders providers = FakeProviders.shared();

    private final Map<String, String> props = providers.serverProperties();

    private final HttpClient http = HttpClient.newHttpClient();

    @Test
    @DisplayName("애플 identityToken은 애플 JWKS의 키로 서명이 맞고, 발급자·대상·nonce(SHA-256)가 애플 규칙대로다")
    void appleIdentityTokenVerifiesWithJwks() throws Exception {
        ProviderUser user = providers.newUser("apple");
        Map<String, Object> body = providers.loginBody(user);
        String[] jwt = ((String) body.get("token")).split("\\.");

        assertThat(verifiesWith(jwks(props.get("chaekmeokja.auth.apple.jwks-uri")), jwt))
                .isTrue();
        JsonNode claims = JSON.readTree(Base64.getUrlDecoder().decode(jwt[1]));
        assertThat(claims.get("iss").asString()).isEqualTo("https://appleid.apple.com");
        assertThat(claims.get("aud").asString()).isEqualTo(props.get("chaekmeokja.auth.apple.client-id"));
        assertThat(claims.get("sub").asString()).isEqualTo(user.id());
        assertThat(claims.get("nonce").asString()).isEqualTo(FakeProviders.sha256Hex((String) body.get("nonce")));
    }

    @Test
    @DisplayName("다른 키로 서명한 토큰은 애플 JWKS로 검증되지 않는다")
    void unknownKeyDoesNotVerify() throws Exception {
        String[] jwt = ((String) providers
                        .loginBodySignedByUnknownKey(providers.newUser("apple"))
                        .get("token"))
                .split("\\.");

        assertThat(verifiesWith(jwks(props.get("chaekmeokja.auth.apple.jwks-uri")), jwt))
                .isFalse();
    }

    @Test
    @DisplayName("애플 코드 교환: 설정의 .p8 키로 만든 client_secret이면 200과 refresh_token, 같은 코드 두 번째는 400 invalid_grant")
    void appleCodeExchange() throws Exception {
        String code = (String) providers.loginBody(providers.newUser("apple")).get("authorizationCode");
        String form = "grant_type=authorization_code&client_id=" + enc(props.get("chaekmeokja.auth.apple.client-id"))
                + "&client_secret=" + enc(clientSecret()) + "&code=" + enc(code);

        HttpResponse<String> first = post(props.get("chaekmeokja.auth.apple.token-uri"), form);
        HttpResponse<String> second = post(props.get("chaekmeokja.auth.apple.token-uri"), form);

        assertThat(first.statusCode()).isEqualTo(200);
        assertThat(JSON.readTree(first.body()).get("refresh_token").asString()).isNotBlank();
        assertThat(second.statusCode()).isEqualTo(400);
        assertThat(JSON.readTree(second.body()).get("error").asString()).isEqualTo("invalid_grant");
        assertThat(providers.exchangedAppleCodes()).containsOnlyOnce(code);
    }

    @Test
    @DisplayName("애플 토큰 해지: 교환 때 받은 refresh_token이면 200이고 해지 목록에 남는다, client_secret이 틀리면 400 invalid_client")
    void appleRevoke() throws Exception {
        ProviderUser user = providers.newUser("apple");
        String code = (String) providers.loginBody(user).get("authorizationCode");
        String clientId = enc(props.get("chaekmeokja.auth.apple.client-id"));
        HttpResponse<String> exchanged = post(
                props.get("chaekmeokja.auth.apple.token-uri"),
                "grant_type=authorization_code&client_id=" + clientId + "&client_secret=" + enc(clientSecret())
                        + "&code=" + enc(code));
        String refreshToken =
                JSON.readTree(exchanged.body()).get("refresh_token").asString();
        String revoke = "&token=" + enc(refreshToken) + "&token_type_hint=refresh_token";

        HttpResponse<String> badClient = post(
                props.get("chaekmeokja.auth.apple.revoke-uri"),
                "client_id=" + clientId + "&client_secret=a.b.c" + revoke);
        assertThat(badClient.statusCode()).isEqualTo(400);
        assertThat(providers.revokedAppleUsers()).doesNotContain(user);

        HttpResponse<String> ok = post(
                props.get("chaekmeokja.auth.apple.revoke-uri"),
                "client_id=" + clientId + "&client_secret=" + enc(clientSecret()) + revoke);
        assertThat(ok.statusCode()).isEqualTo(200);
        assertThat(providers.revokedAppleUsers()).containsOnlyOnce(user);
    }

    @Test
    @DisplayName("애플 토큰 해지 실패 모드: 올바른 요청에도 500이고 해지 목록에 남지 않는다, 끄면 다시 200")
    void appleRevokeFailureMode() throws Exception {
        ProviderUser user = providers.newUser("apple");
        String code = (String) providers.loginBody(user).get("authorizationCode");
        String clientId = enc(props.get("chaekmeokja.auth.apple.client-id"));
        HttpResponse<String> exchanged = post(
                props.get("chaekmeokja.auth.apple.token-uri"),
                "grant_type=authorization_code&client_id=" + clientId + "&client_secret=" + enc(clientSecret())
                        + "&code=" + enc(code));
        String form = "client_id=" + clientId + "&client_secret=" + enc(clientSecret()) + "&token="
                + enc(JSON.readTree(exchanged.body()).get("refresh_token").asString())
                + "&token_type_hint=refresh_token";

        providers.failAppleRevoke();
        try {
            assertThat(post(props.get("chaekmeokja.auth.apple.revoke-uri"), form)
                            .statusCode())
                    .isEqualTo(500);
            assertThat(providers.revokedAppleUsers()).doesNotContain(user);
        } finally {
            providers.reset();
        }
        assertThat(post(props.get("chaekmeokja.auth.apple.revoke-uri"), form).statusCode())
                .isEqualTo(200);
        assertThat(providers.revokedAppleUsers()).containsOnlyOnce(user);
    }

    @Test
    @DisplayName("애플 코드 교환: client_secret 서명이 틀리면 400 invalid_client")
    void appleCodeExchangeRejectsBadClientSecret() throws Exception {
        String code = (String) providers.loginBody(providers.newUser("apple")).get("authorizationCode");
        String form = "grant_type=authorization_code&client_id=" + enc(props.get("chaekmeokja.auth.apple.client-id"))
                + "&client_secret=a.b.c&code=" + enc(code);

        HttpResponse<String> response = post(props.get("chaekmeokja.auth.apple.token-uri"), form);

        assertThat(response.statusCode()).isEqualTo(400);
        assertThat(JSON.readTree(response.body()).get("error").asString()).isEqualTo("invalid_client");
    }

    /** 애플 규칙대로 서버가 만들 client_secret. 설정의 PEM이 그대로 읽히는지도 함께 본다 */
    private String clientSecret() throws Exception {
        String pem = props.get("chaekmeokja.auth.apple.private-key")
                .replace("-----BEGIN PRIVATE KEY-----", "")
                .replace("-----END PRIVATE KEY-----", "")
                .replaceAll("\\s", "");
        PrivateKey key = KeyFactory.getInstance("EC")
                .generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(pem)));
        long now = TestClock.shared().now().getEpochSecond();
        Base64.Encoder b64 = Base64.getUrlEncoder().withoutPadding();
        String header = b64.encodeToString(
                JSON.writeValueAsBytes(Map.of("alg", "ES256", "kid", props.get("chaekmeokja.auth.apple.key-id"))));
        String claims = b64.encodeToString(JSON.writeValueAsBytes(Map.of(
                "iss",
                props.get("chaekmeokja.auth.apple.team-id"),
                "sub",
                props.get("chaekmeokja.auth.apple.client-id"),
                "aud",
                "https://appleid.apple.com",
                "iat",
                now,
                "exp",
                now + 300)));
        Signature signer = Signature.getInstance("SHA256withECDSAinP1363Format");
        signer.initSign(key);
        signer.update((header + "." + claims).getBytes(StandardCharsets.US_ASCII));
        return header + "." + claims + "." + b64.encodeToString(signer.sign());
    }

    private PublicKey jwks(String uri) throws Exception {
        JsonNode key = JSON.readTree(
                        http.send(HttpRequest.newBuilder(URI.create(uri)).build(), HttpResponse.BodyHandlers.ofString())
                                .body())
                .get("keys")
                .get(0);
        Base64.Decoder d = Base64.getUrlDecoder();
        return KeyFactory.getInstance("RSA")
                .generatePublic(new RSAPublicKeySpec(
                        new BigInteger(1, d.decode(key.get("n").asString())),
                        new BigInteger(1, d.decode(key.get("e").asString()))));
    }

    private static boolean verifiesWith(PublicKey key, String[] jwt) throws Exception {
        Signature verifier = Signature.getInstance("SHA256withRSA");
        verifier.initVerify(key);
        verifier.update((jwt[0] + "." + jwt[1]).getBytes(StandardCharsets.US_ASCII));
        return verifier.verify(Base64.getUrlDecoder().decode(jwt[2]));
    }

    private HttpResponse<String> post(String uri, String form) throws Exception {
        return http.send(
                HttpRequest.newBuilder(URI.create(uri))
                        .header("Content-Type", "application/x-www-form-urlencoded")
                        .POST(HttpRequest.BodyPublishers.ofString(form))
                        .build(),
                HttpResponse.BodyHandlers.ofString());
    }

    private static String enc(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
