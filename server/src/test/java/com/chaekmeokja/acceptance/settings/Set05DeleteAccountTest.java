package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * SET-05 사용자는 계정을 지운다, P-DATA-01 지우면 바로 접근이 막힌다. {@code DELETE /me}. 애플 토큰 해지(D01)는 가짜 애플이 받은 요청으로 본다.
 */
class Set05DeleteAccountTest extends AcceptanceTest {

    @Test
    @DisplayName("SET-05 계정을 지우면 → 202, 같은 기기와 다른 기기 모두 액세스 토큰은 401 UNAUTHORIZED, 리프레시 토큰은 401 REFRESH_TOKEN_INVALID")
    void deletionBlocksEveryToken() {
        TestUser phone = signUp();
        TestUser tablet = signUp(phone.identity());

        delete(phone, Map.of("confirm", "DELETE"))
                .expectStatus()
                .isAccepted()
                .expectBody()
                .isEmpty();

        for (TestUser device : new TestUser[] {phone, tablet}) {
            expectError(device.api().get().uri("/me").exchange(), 401, "UNAUTHORIZED");
            expectError(
                    device.api()
                            .patch()
                            .uri("/me/settings")
                            .contentType(MediaType.APPLICATION_JSON)
                            .body(Map.of("reviewEnabled", true))
                            .exchange(),
                    401,
                    "UNAUTHORIZED");
            expectError(refresh(device.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
        }
    }

    @Test
    @DisplayName("SET-05 지운 뒤 같은 애플로 다시 로그인하면 → isNewUser true, 다른 id, 설정은 처음 값, agreements null")
    void signInAgainIsNewAccount() {
        TestUser before = signUp();
        expectJson(
                before.api()
                        .patch()
                        .uri("/me/settings")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of(
                                "reviewEnabled",
                                true,
                                "reviewTime",
                                "08:30",
                                "hidePreview",
                                true,
                                "notificationAsked",
                                true))
                        .exchange(),
                200);
        expectJson(
                before.api()
                        .post()
                        .uri("/me/agreements")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of(
                                "ageConfirmed",
                                true,
                                "termsVersion",
                                "2026-10-01",
                                "privacyVersion",
                                "2026-10-01",
                                "aiProcessingVersion",
                                "2026-11-13"))
                        .exchange(),
                200);
        delete(before, Map.of("confirm", "DELETE")).expectStatus().isAccepted();

        JsonNode login = expectJson(login(before.identity()), 200);

        assertThat(login.get("isNewUser").asBoolean()).isTrue();
        assertThat(login.get("user").get("id").asString()).isNotEqualTo(before.id());
        JsonNode me = expectJson(
                api(login.get("accessToken").asString()).get().uri("/me").exchange(), 200);
        assertThat(me.get("settings").get("reviewEnabled").asBoolean()).isFalse();
        assertThat(me.get("settings").get("reviewTime").asString()).isEqualTo("21:00");
        assertThat(me.get("settings").get("timeZone").asString()).isEqualTo("Asia/Seoul");
        assertThat(me.get("settings").get("hidePreview").asBoolean()).isFalse();
        assertThat(me.get("onboarding").get("notificationAsked").asBoolean()).isFalse();
        assertThat(me.get("agreements").isNull()).isTrue();
    }

    @Test
    @DisplayName(
            "SET-05 계정을 지우면 → 202 전에 가짜 애플이 그 사용자의 해지 요청을 정확히 한 번 받는다(client_secret, token_type_hint refresh_token)")
    void appleTokenRevokedOnce() {
        TestUser phone = signUp();
        signUp(phone.identity()); // 다시 로그인해 애플 토큰이 바뀌어도 해지 요청은 한 번이다(저장한 토큰은 가장 최근 것 하나)

        delete(phone, Map.of("confirm", "DELETE")).expectStatus().isAccepted();

        assertThat(providers().revokedAppleUsers()).containsOnlyOnce(phone.identity());
    }

    @Test
    @DisplayName("SET-05 가짜 애플이 해지에 500을 줘도 → 202, 토큰은 막히고, 다시 로그인하면 새 계정이다")
    void appleRevokeFailureStillDeletes() {
        TestUser user = signUp();
        providers().failAppleRevoke();

        delete(user, Map.of("confirm", "DELETE")).expectStatus().isAccepted();

        assertThat(providers().revokedAppleUsers()).doesNotContain(user.identity());
        expectError(user.api().get().uri("/me").exchange(), 401, "UNAUTHORIZED");
        expectError(refresh(user.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
        JsonNode login = expectJson(login(user.identity()), 200);
        assertThat(login.get("isNewUser").asBoolean()).isTrue();
        assertThat(login.get("user").get("id").asString()).isNotEqualTo(user.id());
    }

    @Test
    @DisplayName("SET-05 지운 계정의 deviceId를 다른 계정이 등록한 뒤 해제하면 → 204, 다시 해제하면 404 NOT_FOUND")
    void deletedAccountsDeviceIsGone() {
        TestUser owner = signUp();
        TestUser next = signUp();
        String deviceId = UUID.randomUUID().toString();
        putDevice(owner, deviceId).expectStatus().isNoContent();
        delete(owner, Map.of("confirm", "DELETE")).expectStatus().isAccepted();

        putDevice(next, deviceId).expectStatus().isNoContent();

        next.api()
                .delete()
                .uri("/me/devices/{deviceId}", deviceId)
                .exchange()
                .expectStatus()
                .isNoContent();
        expectError(next.api().delete().uri("/me/devices/{deviceId}", deviceId).exchange(), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("SET-05 confirm이 없으면 → 422 VALIDATION_FAILED, 계정은 그대로(GET /me 200)")
    void confirmMissing() {
        expectNotDeleted(Map.of("reason", Map.of("code", "not_using")));
    }

    @Test
    @DisplayName("SET-05 본문이 없으면 → 422 VALIDATION_FAILED, 계정은 그대로")
    void noBody() {
        TestUser user = signUp();

        expectError(user.api().delete().uri("/me").exchange(), 422, "VALIDATION_FAILED");

        expectJson(user.api().get().uri("/me").exchange(), 200);
    }

    @Test
    @DisplayName("SET-05 confirm이 정확히 DELETE가 아니면(delete) → 422 VALIDATION_FAILED, 계정은 그대로")
    void confirmLowerCase() {
        expectNotDeleted(Map.of("confirm", "delete"));
    }

    @Test
    @DisplayName("SET-05 사유 text가 201자면 → 422 VALIDATION_FAILED, 계정은 그대로")
    void reasonTextTooLong() {
        expectNotDeleted(Map.of("confirm", "DELETE", "reason", Map.of("code", "other", "text", "가".repeat(201))));
    }

    @Test
    @DisplayName("SET-05 사유 code가 목록에 없으면(bored) → 422 VALIDATION_FAILED, 계정은 그대로")
    void unknownReasonCode() {
        expectNotDeleted(Map.of("confirm", "DELETE", "reason", Map.of("code", "bored")));
    }

    @ParameterizedTest
    @ValueSource(strings = {"not_using", "missing_feature", "privacy", "hard_to_use", "other"})
    @DisplayName("SET-05 사유 code 다섯 개는 모두 → 202")
    void everyReasonCode(String code) {
        TestUser user = signUp();

        delete(user, Map.of("confirm", "DELETE", "reason", Map.of("code", code)))
                .expectStatus()
                .isAccepted();

        expectError(user.api().get().uri("/me").exchange(), 401, "UNAUTHORIZED");
    }

    @Test
    @DisplayName("SET-05 사유 text가 한글 200자면 → 202")
    void reasonText200() {
        TestUser user = signUp();

        delete(user, Map.of("confirm", "DELETE", "reason", Map.of("code", "other", "text", "가".repeat(200))))
                .expectStatus()
                .isAccepted();

        expectError(user.api().get().uri("/me").exchange(), 401, "UNAUTHORIZED");
    }

    @Test
    @DisplayName("SET-05 로그인하지 않았거나 발급하지 않은 토큰이면 DELETE /me → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(
                api(),
                c -> c.method(HttpMethod.DELETE)
                        .uri("/me")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("confirm", "DELETE"))
                        .exchange());
    }

    private void expectNotDeleted(Map<String, Object> body) {
        TestUser user = signUp();

        expectError(delete(user, body), 422, "VALIDATION_FAILED");

        expectJson(user.api().get().uri("/me").exchange(), 200);
        expectJson(refresh(user.refreshToken()), 200);
    }

    private static RestTestClient.ResponseSpec delete(TestUser user, Map<String, Object> body) {
        return user.api()
                .method(HttpMethod.DELETE)
                .uri("/me")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    private static RestTestClient.ResponseSpec putDevice(TestUser user, String deviceId) {
        return user.api()
                .put()
                .uri("/me/devices/{deviceId}", deviceId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("platform", "ios", "pushToken", "push-" + deviceId, "appVersion", "1.0.0"))
                .exchange();
    }

    private RestTestClient.ResponseSpec refresh(String refreshToken) {
        return api().post()
                .uri("/auth/refresh")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("refreshToken", refreshToken))
                .exchange();
    }
}
