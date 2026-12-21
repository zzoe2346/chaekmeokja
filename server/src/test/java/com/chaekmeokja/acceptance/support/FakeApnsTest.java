package com.chaekmeokja.acceptance.support;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.KeyFactory;
import java.security.KeyPairGenerator;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.spec.ECGenParameterSpec;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Duration;
import java.util.Base64;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;

/**
 * 가짜 APNs가 APNs처럼 답하고 기록하는지 서버 없이 확인한다. 구현이 인수 테스트에 걸렸을 때 가짜가 아니라 구현을 의심할 수 있게 해 둔다.
 * 서버가 쓰는 JDK {@code HttpClient}(HTTP/2 요청)로 부른다.
 */
class FakeApnsTest {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final FakeApns apns = FakeApns.shared();

    private final Map<String, String> props = apns.serverProperties();

    private final HttpClient http =
            HttpClient.newBuilder().version(HttpClient.Version.HTTP_2).build();

    @AfterEach
    void reset() {
        apns.reset();
    }

    @Test
    @DisplayName("서버 설정의 키로 서명한 JWT와 본문을 보내면 → 200, 경로·헤더·본문이 기록되고 서명 확인 통과, kid·iss·iat를 읽는다")
    void recordsAndVerifies() throws Exception {
        String token = FakeApns.newToken();
        String jwt = jwt(
                privateKey(props.get("chaekmeokja.push.apns.private-key")),
                FakeApns.KEY_ID,
                FakeApns.TEAM_ID,
                1_800_000_000L);

        HttpResponse<String> response = post(token, "bearer " + jwt, "{\"aps\":{\"alert\":{\"title\":\"t\"}}}");

        assertThat(response.statusCode()).isEqualTo(200);
        assertThat(apns.requests(token)).hasSize(1);
        FakeApns.Request request = apns.requests(token).get(0);
        assertThat(request.path()).isEqualTo("/3/device/" + token);
        assertThat(request.header("apns-topic")).isEqualTo(FakeApns.TOPIC);
        assertThat(request.json().path("aps").path("alert").path("title").asString())
                .isEqualTo("t");
        assertThat(request.jwt().verified()).isTrue();
        assertThat(request.jwt().kid()).isEqualTo(FakeApns.KEY_ID);
        assertThat(request.jwt().iss()).isEqualTo(FakeApns.TEAM_ID);
        assertThat(request.jwt().iat()).isEqualTo(1_800_000_000L);
        assertThat(apns.requests(FakeApns.newToken())).isEmpty();
    }

    @Test
    @DisplayName("다른 키로 서명한 JWT → 기록은 되고 verified false")
    void otherKeyIsNotVerified() throws Exception {
        String token = FakeApns.newToken();
        KeyPairGenerator gen = KeyPairGenerator.getInstance("EC");
        gen.initialize(new ECGenParameterSpec("secp256r1"));

        post(token, "bearer " + jwt(gen.generateKeyPair().getPrivate(), FakeApns.KEY_ID, FakeApns.TEAM_ID, 1L), "{}");

        assertThat(apns.requests(token).get(0).jwt().verified()).isFalse();
    }

    @Test
    @DisplayName("토큰에 정한 응답 → 그 상태와 {\"reason\"}, 다른 토큰은 200")
    void respondsPerToken() throws Exception {
        String token = FakeApns.newToken();
        apns.respond(token, 410, "Unregistered");

        HttpResponse<String> response = post(token, "bearer x", "{}");

        assertThat(response.statusCode()).isEqualTo(410);
        assertThat(JSON.readTree(response.body()).path("reason").asString()).isEqualTo("Unregistered");
        assertThat(post(FakeApns.newToken(), "bearer x", "{}").statusCode()).isEqualTo(200);
    }

    @Test
    @DisplayName("붙잡은 토큰 → 풀 때까지 답하지 않고, 풀면 200")
    void holdsUntilReleased() throws Exception {
        String token = FakeApns.newToken();
        FakeApns.Hold hold = apns.hold(token);

        CompletableFuture<HttpResponse<String>> pending = CompletableFuture.supplyAsync(() -> {
            try {
                return post(token, "bearer x", "{}");
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
        });

        assertThat(hold.awaitArrived(Duration.ofSeconds(5))).isTrue();
        assertThat(pending).isNotDone();
        hold.release();
        assertThat(pending.get().statusCode()).isEqualTo(200);
        assertThat(hold.arrived()).isEqualTo(1);
    }

    private HttpResponse<String> post(String token, String authorization, String body) throws Exception {
        HttpRequest request = HttpRequest.newBuilder(
                        URI.create(props.get("chaekmeokja.push.apns.base-url") + "/3/device/" + token))
                .header("authorization", authorization)
                .header("apns-topic", FakeApns.TOPIC)
                .POST(HttpRequest.BodyPublishers.ofString(body))
                .build();
        return http.send(request, HttpResponse.BodyHandlers.ofString());
    }

    private static PrivateKey privateKey(String pem) throws Exception {
        String base64 = pem.replace("-----BEGIN PRIVATE KEY-----", "")
                .replace("-----END PRIVATE KEY-----", "")
                .replaceAll("\\s", "");
        return KeyFactory.getInstance("EC")
                .generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(base64)));
    }

    private static String jwt(PrivateKey key, String kid, String iss, long iat) throws Exception {
        Base64.Encoder b64 = Base64.getUrlEncoder().withoutPadding();
        String header = b64.encodeToString(JSON.writeValueAsBytes(Map.of("alg", "ES256", "kid", kid)));
        String claims = b64.encodeToString(JSON.writeValueAsBytes(Map.of("iss", iss, "iat", iat)));
        Signature signer = Signature.getInstance("SHA256withECDSAinP1363Format");
        signer.initSign(key);
        signer.update((header + "." + claims).getBytes(StandardCharsets.US_ASCII));
        return header + "." + claims + "." + b64.encodeToString(signer.sign());
    }
}
