package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * AUTH-04 처음 가입한 사용자는 나이 확인과 약관 고지를 거친다. {@code POST /me/agreements}, {@code GET /me}의 {@code agreements}. 지금 버전은 서버 설정(application.yml)의 {@code 2026-10-01}이다.
 */
class Auth04AgreementsTest extends AcceptanceTest {

    private static final String VERSION = "2026-10-01";

    /** AI 처리 안내 버전. 지금 서버는 이 칸을 무시하고, 새 서버는 맞아야 받는다. */
    private static final String AI = "2026-11-13";

    @Test
    @DisplayName("AUTH-04 가입 직후 GET /me → agreements 키는 있고 값은 null")
    void nullAfterSignUp() {
        JsonNode me = me(signUp());

        assertThat(me.has("agreements")).isTrue();
        assertThat(me.get("agreements").isNull()).isTrue();
    }

    @Test
    @DisplayName("AUTH-04 약관 버전이 없으면 → 422 VALIDATION_FAILED, agreements는 여전히 null")
    void termsVersionMissing() {
        expectRejected(Map.of("ageConfirmed", true, "privacyVersion", VERSION, "aiProcessingVersion", AI));
    }

    @Test
    @DisplayName("AUTH-04 개인정보 처리방침 버전이 없으면 → 422 VALIDATION_FAILED, agreements는 여전히 null")
    void privacyVersionMissing() {
        expectRejected(Map.of("ageConfirmed", true, "termsVersion", VERSION, "aiProcessingVersion", AI));
    }

    @Test
    @DisplayName("AUTH-04 약관 버전이 서버 설정과 다르면 → 422 VALIDATION_FAILED, agreements는 여전히 null")
    void termsVersionDiffers() {
        expectRejected(Map.of(
                "ageConfirmed",
                true,
                "termsVersion",
                "2026-09-01",
                "privacyVersion",
                VERSION,
                "aiProcessingVersion",
                AI));
    }

    @Test
    @DisplayName("AUTH-04 개인정보 처리방침 버전이 서버 설정과 다르면 → 422 VALIDATION_FAILED, agreements는 여전히 null")
    void privacyVersionDiffers() {
        expectRejected(Map.of(
                "ageConfirmed",
                true,
                "termsVersion",
                VERSION,
                "privacyVersion",
                "2026-12-01",
                "aiProcessingVersion",
                AI));
    }

    @Test
    @DisplayName("AUTH-04 로그인하지 않았거나 발급하지 않은 토큰이면 POST /me/agreements → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/me/agreements")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of(
                                "ageConfirmed",
                                true,
                                "termsVersion",
                                VERSION,
                                "privacyVersion",
                                VERSION,
                                "aiProcessingVersion",
                                AI))
                        .exchange());
    }

    private void expectRejected(Map<String, Object> body) {
        TestUser user = signUp();

        expectError(confirm(user, body), 422, "VALIDATION_FAILED");

        assertThat(me(user).get("agreements").isNull()).isTrue();
    }

    private JsonNode me(TestUser user) {
        return expectJson(user.api().get().uri("/me").exchange(), 200);
    }

    private static RestTestClient.ResponseSpec confirm(TestUser user, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/me/agreements")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }
}
