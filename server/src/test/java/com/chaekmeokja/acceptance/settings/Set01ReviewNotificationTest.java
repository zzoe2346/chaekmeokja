package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * SET-01 복습 알림을 켜고 끄고 시간과 시간대를 바꾼다, ACT-06 알림을 물어봤음을 남긴다(칸만).
 * {@code GET /me}, {@code PATCH /me/settings}.
 */
class Set01ReviewNotificationTest extends AcceptanceTest {

    @Test
    @DisplayName("SET-01 가입 직후 GET /me → 알림 꺼짐, 21:00, Asia/Seoul, 미리보기 숨김 꺼짐, notificationAsked false")
    void defaultsAfterSignUp() {
        JsonNode me = me(signUp());

        assertThat(me.get("settings").get("reviewEnabled").asBoolean()).isFalse();
        assertThat(me.get("settings").get("reviewTime").asString()).isEqualTo("21:00");
        assertThat(me.get("settings").get("timeZone").asString()).isEqualTo("Asia/Seoul");
        assertThat(me.get("settings").get("hidePreview").asBoolean()).isFalse();
        assertThat(me.get("onboarding").get("notificationAsked").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("SET-01 알림을 켜면 → 200, 본문이 GET /me와 같고 나머지 칸은 그대로")
    void enableReview() {
        TestUser user = signUp();

        JsonNode body = expectJson(patch(user, Map.of("reviewEnabled", true)), 200);

        assertThat(body).isEqualTo(me(user));
        assertThat(body.get("settings").get("reviewEnabled").asBoolean()).isTrue();
        assertThat(body.get("settings").get("reviewTime").asString()).isEqualTo("21:00");
        assertThat(body.get("settings").get("timeZone").asString()).isEqualTo("Asia/Seoul");
        assertThat(body.get("settings").get("hidePreview").asBoolean()).isFalse();
        assertThat(body.get("onboarding").get("notificationAsked").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("SET-01 알림 시각만 08:30으로 바꾸면 → 200, 본문이 GET /me와 같고 나머지 칸은 그대로")
    void changeReviewTime() {
        TestUser user = signUp();

        JsonNode body = expectJson(patch(user, Map.of("reviewTime", "08:30")), 200);

        assertThat(body).isEqualTo(me(user));
        assertThat(body.get("settings").get("reviewTime").asString()).isEqualTo("08:30");
        assertThat(body.get("settings").get("reviewEnabled").asBoolean()).isFalse();
        assertThat(body.get("settings").get("timeZone").asString()).isEqualTo("Asia/Seoul");
    }

    @Test
    @DisplayName("ACT-06 notificationAsked만 보내면 → 200, onboarding.notificationAsked true, 설정은 그대로")
    void notificationAsked() {
        TestUser user = signUp();

        JsonNode body = expectJson(patch(user, Map.of("notificationAsked", true)), 200);

        assertThat(body).isEqualTo(me(user));
        assertThat(body.get("onboarding").get("notificationAsked").asBoolean()).isTrue();
        assertThat(body.get("settings").get("reviewEnabled").asBoolean()).isFalse();
        assertThat(body.get("settings").get("reviewTime").asString()).isEqualTo("21:00");
    }

    @Test
    @DisplayName("SET-01 빈 본문 {} → 200, 아무것도 바뀌지 않는다")
    void emptyPatchChangesNothing() {
        TestUser user = signUp();
        JsonNode before = me(user);

        JsonNode body = expectJson(patch(user, Map.of()), 200);

        assertThat(body).isEqualTo(before);
    }

    @ParameterizedTest
    @ValueSource(strings = {"00:00", "23:30"})
    @DisplayName("SET-01 30분 단위 경계 시각 → 200, 그 시각으로 바뀐다")
    void acceptsHalfHourBoundaries(String time) {
        TestUser user = signUp();

        JsonNode body = expectJson(patch(user, Map.of("reviewTime", time)), 200);

        assertThat(body.get("settings").get("reviewTime").asString()).isEqualTo(time);
    }

    @ParameterizedTest
    @ValueSource(strings = {"08:15", "08:29", "08:31", "23:59", "24:00", "0830"})
    @DisplayName("SET-01 30분 단위가 아니거나 HH:mm이 아닌 시각 → 422 VALIDATION_FAILED, 맞추어 주지 않고 그대로")
    void rejectsOffStepTimes(String time) {
        TestUser user = signUp();

        expectError(patch(user, Map.of("reviewTime", time)), 422, "VALIDATION_FAILED");

        assertThat(me(user).get("settings").get("reviewTime").asString()).isEqualTo("21:00");
    }

    @Test
    @DisplayName("SET-01 reviewTime을 null로 보내면 → 422 VALIDATION_FAILED, 지워지지 않는다")
    void rejectsNullReviewTime() {
        TestUser user = signUp();
        Map<String, Object> body = new HashMap<>();
        body.put("reviewTime", null);

        expectError(patch(user, body), 422, "VALIDATION_FAILED");

        assertThat(me(user).get("settings").get("reviewTime").asString()).isEqualTo("21:00");
    }

    @Test
    @DisplayName("SET-01 null인 칸이 있으면 함께 보낸 다른 칸도 바뀌지 않는다(422 VALIDATION_FAILED)")
    void nullFieldRejectsWholeRequest() {
        TestUser user = signUp();
        Map<String, Object> body = new HashMap<>();
        body.put("reviewEnabled", true);
        body.put("hidePreview", null);

        expectError(patch(user, body), 422, "VALIDATION_FAILED");

        assertThat(me(user).get("settings").get("reviewEnabled").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("SET-01 reviewEnabled가 boolean이 아니면 → 422 VALIDATION_FAILED")
    void rejectsNonBoolean() {
        TestUser user = signUp();

        expectError(patch(user, Map.of("reviewEnabled", "yes")), 422, "VALIDATION_FAILED");

        assertThat(me(user).get("settings").get("reviewEnabled").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("SET-01 시간대를 America/New_York으로 바꾸면 → 200, reviewTime(현지 시각)은 그대로")
    void changeTimeZoneKeepsLocalTime() {
        TestUser user = signUp();
        expectJson(patch(user, Map.of("reviewTime", "08:30")), 200);

        JsonNode body = expectJson(patch(user, Map.of("timeZone", "America/New_York")), 200);

        assertThat(body).isEqualTo(me(user));
        assertThat(body.get("settings").get("timeZone").asString()).isEqualTo("America/New_York");
        assertThat(body.get("settings").get("reviewTime").asString()).isEqualTo("08:30");
        assertThat(body.get("settings").get("reviewEnabled").asBoolean()).isFalse();
        assertThat(body.get("settings").get("hidePreview").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("SET-01 모르는 시간대 Mars/Olympus → 422 VALIDATION_FAILED, 시간대와 reviewTime은 그대로")
    void rejectsUnknownTimeZone() {
        TestUser user = signUp();

        expectError(patch(user, Map.of("timeZone", "Mars/Olympus")), 422, "VALIDATION_FAILED");

        JsonNode me = me(user);
        assertThat(me.get("settings").get("timeZone").asString()).isEqualTo("Asia/Seoul");
        assertThat(me.get("settings").get("reviewTime").asString()).isEqualTo("21:00");
    }

    @Test
    @DisplayName("SET-01 칸이 다른 PATCH 네 개가 동시에 오면 → 모두 200이고 네 칸 모두 반영된다(10번)")
    void concurrentPatchesOfDifferentFieldsAllApply() {
        List<Map<String, Object>> bodies = List.of(
                Map.of("reviewEnabled", true),
                Map.of("reviewTime", "08:30"),
                Map.of("timeZone", "America/New_York"),
                Map.of("hidePreview", true));
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();

            List<ApiResponse> responses = Concurrently.run(4, i -> ApiResponse.of(patch(user, bodies.get(i))));

            assertThat(responses)
                    .extracting(ApiResponse::status)
                    .as("%d번째 판", round + 1)
                    .containsOnly(200);
            JsonNode settings = me(user).get("settings");
            assertThat(settings.get("reviewEnabled").asBoolean())
                    .as("%d번째 판", round + 1)
                    .isTrue();
            assertThat(settings.get("reviewTime").asString())
                    .as("%d번째 판", round + 1)
                    .isEqualTo("08:30");
            assertThat(settings.get("timeZone").asString())
                    .as("%d번째 판", round + 1)
                    .isEqualTo("America/New_York");
            assertThat(settings.get("hidePreview").asBoolean())
                    .as("%d번째 판", round + 1)
                    .isTrue();
        }
    }

    @Test
    @DisplayName("SET-01 로그인하지 않았거나 발급하지 않은 토큰이면 GET /me와 PATCH /me/settings → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(api(), c -> c.get().uri("/me").exchange());
        expectLoginRequired(
                api(),
                c -> c.patch()
                        .uri("/me/settings")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("reviewEnabled", true))
                        .exchange());
    }

    private JsonNode me(TestUser user) {
        return expectJson(user.api().get().uri("/me").exchange(), 200);
    }

    private static RestTestClient.ResponseSpec patch(TestUser user, Map<String, Object> body) {
        return user.api()
                .patch()
                .uri("/me/settings")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }
}
