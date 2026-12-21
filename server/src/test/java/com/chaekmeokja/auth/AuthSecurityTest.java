package com.chaekmeokja.auth;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiAssertions;
import com.chaekmeokja.acceptance.support.ProviderUser;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 인수 테스트에 없는 보안 경계(reviewer 지적에서). 인수 테스트 바탕을 빌려 실제 HTTP로 본다.
 */
class AuthSecurityTest extends AcceptanceTest {

    @Test
    @DisplayName("공개 API는 Authorization 헤더를 읽지 않는다: 틀린 토큰을 달아도 로그인 200, 앱 설정 200")
    void publicApiIgnoresBearerHeader() {
        ProviderUser identity = providers().newUser("apple");

        ApiAssertions.expectJson(
                api("expired-or-broken")
                        .post()
                        .uri("/auth/apple/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(providers().loginBody(identity))
                        .exchange(),
                200);
        api("expired-or-broken")
                .get()
                .uri("/app-config")
                .exchange()
                .expectStatus()
                .isOk();
    }

    @Test
    @DisplayName("만료된 액세스 토큰을 단 채 갱신해도 → 200(UNAUTHORIZED를 주면 앱이 갱신을 끝없이 다시 부른다)")
    void refreshIgnoresExpiredAccessToken() {
        TestUser user = signUp();
        clock().advance(Duration.ofHours(2));

        ApiAssertions.expectJson(
                api(user.accessToken())
                        .post()
                        .uri("/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("refreshToken", user.refreshToken()))
                        .exchange(),
                200);
    }

    @Test
    @DisplayName("만료된 rotated 리프레시 토큰이 다시 오면 → 401만, 같은 계정의 다른 기기는 끊기지 않는다")
    void expiredRotatedTokenIsNotTheft() {
        TestUser phone = signUp();
        ApiAssertions.expectJson(refresh(phone.refreshToken()), 200); // phone.refreshToken()은 이제 rotated
        clock().advance(Duration.ofDays(30)); // 그 토큰은 만료됐다
        TestUser tablet = signUp(phone.identity()); // 같은 사람이 새 기기에서 로그인

        ApiAssertions.expectError(refresh(phone.refreshToken()), 401, "REFRESH_TOKEN_INVALID");

        ApiAssertions.expectJson(refresh(tablet.refreshToken()), 200);
    }

    @Test
    @DisplayName("actuator는 헬스 체크만 열려 있다")
    void onlyHealthIsOpen() {
        RestTestClient actuator = RestTestClient.bindToServer()
                .baseUrl(rawUri("").toString().replace("/v1", ""))
                .build();

        actuator.get().uri("/actuator/health").exchange().expectStatus().isOk();
        actuator.get().uri("/actuator/env").exchange().expectStatus().isUnauthorized();
    }

    @Test
    @DisplayName("다른 사람의 authorizationCode를 섞어 보내면 → 401 PROVIDER_TOKEN_INVALID, 계정을 만들지 않는다")
    void codeMustBelongToIdentityTokenOwner() {
        ProviderUser me = providers().newUser("apple");
        Map<String, Object> body = new HashMap<>(providers().loginBody(me));
        body.put(
                "authorizationCode",
                providers().loginBody(providers().newUser("apple")).get("authorizationCode"));

        ApiAssertions.expectError(login("apple", body), 401, "PROVIDER_TOKEN_INVALID");

        assertThat(ApiAssertions.expectJson(login(me), 200).get("isNewUser").asBoolean())
                .isTrue();
    }

    private RestTestClient.ResponseSpec refresh(String refreshToken) {
        return api().post()
                .uri("/auth/refresh")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("refreshToken", refreshToken))
                .exchange();
    }
}
