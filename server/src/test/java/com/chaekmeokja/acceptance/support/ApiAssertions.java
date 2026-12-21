package com.chaekmeokja.acceptance.support;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 인수 테스트의 공통 단언. 에러는 {@link #expectError}로 확인한다.
 * <p>
 * 엔드포인트마다 붙이는 공통 검사도 여기 둔다: 로그인하지 않으면 401({@link #expectLoginRequired}),
 * 다른 사용자의 리소스면 404({@link #expectHiddenFromOtherUser}).
 */
public final class ApiAssertions {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private static final Base64.Encoder B64URL = Base64.getUrlEncoder().withoutPadding();

    private ApiAssertions() {}

    /**
     * HTTP 상태, {@code code}, 비어 있지 않은 {@code message}, 객체인 {@code details}를 확인하고 본문을 돌려준다.
     * {@code details} 안의 값(예: ACCOUNT_EXISTS의 linkToken)은 돌려받은 본문으로 확인한다.
     */
    public static JsonNode expectError(RestTestClient.ResponseSpec response, int status, String code) {
        byte[] body = response.expectStatus()
                .isEqualTo(status)
                .expectBody()
                .jsonPath("$.code")
                .isEqualTo(code)
                .jsonPath("$.message")
                .isNotEmpty()
                .jsonPath("$.details")
                .isMap()
                .returnResult()
                .getResponseBody();
        return ApiResponse.parse(body);
    }

    /** HTTP 상태를 확인하고 JSON 본문을 돌려준다. 본문 칸은 받은 쪽에서 AssertJ로 확인한다 */
    public static JsonNode expectJson(RestTestClient.ResponseSpec response, int status) {
        byte[] body = response.expectStatus()
                .isEqualTo(status)
                .expectBody()
                .returnResult()
                .getResponseBody();
        JsonNode json = ApiResponse.parse(body);
        if (json.isMissingNode()) {
            throw new AssertionError("JSON 본문이 없다(상태 " + status + ")");
        }
        return json;
    }

    /**
     * 로그인이 필요한 엔드포인트의 공통 검사: 토큰 없이, 그리고 책먹자가 발급하지 않은 토큰으로 부르면 모두
     * {@code 401 UNAUTHORIZED}. 발급하지 않은 토큰은 네 가지다: 모양부터 틀린 값, 서명 없는 JWT({@code alg none}),
     * 모르는 키로 서명한 JWT, 애플 identityToken을 액세스 토큰처럼 보낸 것. 서명을 보지 않고 JWT를 풀기만 하는 구현을 잡는다.
     * 만료된 토큰은 시간을 움직여야 해서 P-AUTH-01 테스트가 따로 본다.
     *
     * @param anonymous 인증 없는 클라이언트({@code api()})
     * @param call 클라이언트를 받아 요청을 보내는 함수. 예: {@code c -> c.get().uri("/me").exchange()}
     */
    public static void expectLoginRequired(
            RestTestClient anonymous, Function<RestTestClient, RestTestClient.ResponseSpec> call) {
        expectError(call.apply(anonymous), 401, "UNAUTHORIZED");
        for (String token : forgedAccessTokens()) {
            RestTestClient forged = anonymous
                    .mutate()
                    .defaultHeader("Authorization", "Bearer " + token)
                    .build();
            expectError(call.apply(forged), 401, "UNAUTHORIZED");
        }
    }

    /** 책먹자가 발급하지 않은 액세스 토큰들. JWT는 아직 유효 기간 안이고 sub는 사용자 ID 모양이다 */
    private static List<String> forgedAccessTokens() {
        long now = TestClock.shared().now().getEpochSecond();
        Map<String, Object> claims =
                Map.of("sub", "us_" + UUID.randomUUID().toString().replace("-", ""), "iat", now, "exp", now + 3600);
        String payload = b64Json(claims);
        String unsigned = b64Json(Map.of("alg", "none", "typ", "JWT")) + "." + payload + ".";
        String hsInput = b64Json(Map.of("alg", "HS256", "typ", "JWT")) + "." + payload;
        String signedByStranger = hsInput + "." + B64URL.encodeToString(hmac(hsInput));
        FakeProviders providers = FakeProviders.shared();
        String appleIdentityToken =
                (String) providers.loginBody(providers.newUser("apple")).get("token");
        return List.of("not-a-chaekmeokja-token", unsigned, signedByStranger, appleIdentityToken);
    }

    private static String b64Json(Map<String, Object> value) {
        return B64URL.encodeToString(JSON.writeValueAsBytes(value));
    }

    private static byte[] hmac(String input) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(UUID.randomUUID().toString().getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            return mac.doFinal(input.getBytes(StandardCharsets.US_ASCII));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    /**
     * 다른 사용자의 리소스 공통 검사: 리소스 주인이 아닌 사용자가 부르면 {@code 404 NOT_FOUND}(있는지조차 알려 주지 않는다).
     *
     * @param stranger 리소스 주인이 아닌 사용자
     * @param call 클라이언트를 받아 주인의 리소스에 요청을 보내는 함수
     */
    public static void expectHiddenFromOtherUser(
            TestUser stranger, Function<RestTestClient, RestTestClient.ResponseSpec> call) {
        expectError(call.apply(stranger.api()), 404, "NOT_FOUND");
    }
}
