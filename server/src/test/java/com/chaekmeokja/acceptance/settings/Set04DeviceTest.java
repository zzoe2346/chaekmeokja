package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * RVW-01(등록만) 이 기기의 푸시 토큰을 등록·갱신한다, SET-04 로그아웃할 때 이 기기의 푸시를 끈다.
 * {@code PUT}·{@code DELETE /me/devices/{deviceId}}.
 */
class Set04DeviceTest extends AcceptanceTest {

    @Test
    @DisplayName("RVW-01 처음 등록하면 → 204, 같은 기기를 다시 등록(덮어쓰기)해도 → 204")
    void registerAndOverwrite() {
        TestUser user = signUp();
        String deviceId = newDeviceId();

        register(user, deviceId, body("push-1")).expectStatus().isNoContent();
        register(user, deviceId, body("push-2")).expectStatus().isNoContent();

        unregister(user, deviceId).expectStatus().isNoContent();
    }

    @ParameterizedTest
    @ValueSource(strings = {"not-a-uuid", "1-1-1-1-1", "123e4567e89b12d3a456426614174000"})
    @DisplayName("RVW-01 deviceId가 UUID가 아니면 → 422 VALIDATION_FAILED")
    void rejectsNonUuid(String deviceId) {
        expectError(register(signUp(), deviceId, body("push-1")), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("RVW-01 platform이 ios가 아니면(android) → 422 VALIDATION_FAILED, 등록되지 않는다")
    void rejectsAndroid() {
        TestUser user = signUp();
        String deviceId = newDeviceId();

        expectError(
                register(user, deviceId, Map.of("platform", "android", "pushToken", "push-1", "appVersion", "1.0.0")),
                422,
                "VALIDATION_FAILED");

        expectError(unregister(user, deviceId), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("RVW-01 pushToken이 빈 값이면 → 422 VALIDATION_FAILED, 등록되지 않는다")
    void rejectsBlankPushToken() {
        TestUser user = signUp();
        String deviceId = newDeviceId();

        expectError(
                register(user, deviceId, Map.of("platform", "ios", "pushToken", "", "appVersion", "1.0.0")),
                422,
                "VALIDATION_FAILED");

        expectError(unregister(user, deviceId), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("RVW-01 appVersion이 빈 값이면 → 422 VALIDATION_FAILED, 등록되지 않는다")
    void rejectsBlankAppVersion() {
        TestUser user = signUp();
        String deviceId = newDeviceId();

        expectError(
                register(user, deviceId, Map.of("platform", "ios", "pushToken", "push-1", "appVersion", " ")),
                422,
                "VALIDATION_FAILED");

        expectError(unregister(user, deviceId), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("SET-04 대문자로 등록한 deviceId를 소문자로 해제해도 → 204(같은 기기)")
    void deviceIdIgnoresCase() {
        TestUser user = signUp();
        String deviceId = newDeviceId();
        register(user, deviceId, body("push-1")).expectStatus().isNoContent();

        unregister(user, deviceId.toLowerCase()).expectStatus().isNoContent();
    }

    @Test
    @DisplayName("SET-04 등록한 기기를 해제하면 → 204, 다시 해제하면 → 404 NOT_FOUND")
    void unregisterTwice() {
        TestUser user = signUp();
        String deviceId = newDeviceId();
        register(user, deviceId, body("push-1")).expectStatus().isNoContent();

        unregister(user, deviceId).expectStatus().isNoContent();
        expectError(unregister(user, deviceId), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("SET-04 등록하지 않은 기기를 해제하면 → 404 NOT_FOUND")
    void unregisterUnknown() {
        expectError(unregister(signUp(), newDeviceId()), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("SET-04 A의 기기를 B가 해제하면 → 404 NOT_FOUND, 그 뒤 A가 해제하면 → 204")
    void cannotUnregisterOthersDevice() {
        TestUser a = signUp();
        TestUser b = signUp();
        String deviceId = newDeviceId();
        register(a, deviceId, body("push-a")).expectStatus().isNoContent();

        expectError(unregister(b, deviceId), 404, "NOT_FOUND");

        unregister(a, deviceId).expectStatus().isNoContent();
    }

    @Test
    @DisplayName("RVW-01 A가 등록한 deviceId를 B가 등록하면 → 204, B로 옮겨져 A의 해제는 404 NOT_FOUND, B의 해제는 204")
    void reRegisterMovesDeviceToNewAccount() {
        TestUser a = signUp();
        TestUser b = signUp();
        String deviceId = newDeviceId();
        register(a, deviceId, body("push-a")).expectStatus().isNoContent();

        register(b, deviceId, body("push-b")).expectStatus().isNoContent();

        expectError(unregister(a, deviceId), 404, "NOT_FOUND");
        unregister(b, deviceId).expectStatus().isNoContent();
    }

    @Test
    @DisplayName("RVW-01 같은 deviceId PUT 다섯 개가 동시에 오면 → 모두 204, 그 뒤 해제는 한 번만 204(행은 하나)")
    void concurrentRegisterKeepsOneRow() {
        TestUser user = signUp();
        String deviceId = newDeviceId();

        List<ApiResponse> responses =
                Concurrently.run(5, i -> ApiResponse.of(register(user, deviceId, body("push-" + i))));

        assertThat(responses).extracting(ApiResponse::status).containsOnly(204);
        unregister(user, deviceId).expectStatus().isNoContent();
        expectError(unregister(user, deviceId), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("SET-04 로그인하지 않았거나 발급하지 않은 토큰이면 PUT·DELETE /me/devices/{deviceId} → 401 UNAUTHORIZED")
    void loginRequired() {
        String deviceId = newDeviceId();
        expectLoginRequired(
                api(),
                c -> c.put()
                        .uri("/me/devices/{deviceId}", deviceId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(body("push-1"))
                        .exchange());
        expectLoginRequired(
                api(), c -> c.delete().uri("/me/devices/{deviceId}", deviceId).exchange());
    }

    private static String newDeviceId() {
        return UUID.randomUUID().toString().toUpperCase();
    }

    private static Map<String, Object> body(String pushToken) {
        return Map.of("platform", "ios", "pushToken", pushToken, "appVersion", "1.0.0");
    }

    private static RestTestClient.ResponseSpec register(TestUser user, String deviceId, Map<String, Object> body) {
        return user.api()
                .put()
                .uri("/me/devices/{deviceId}", deviceId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    private static RestTestClient.ResponseSpec unregister(TestUser user, String deviceId) {
        return user.api().delete().uri("/me/devices/{deviceId}", deviceId).exchange();
    }
}
