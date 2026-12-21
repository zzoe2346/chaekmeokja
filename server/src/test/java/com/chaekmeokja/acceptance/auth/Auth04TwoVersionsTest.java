package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import com.chaekmeokja.acceptance.support.TestUser;
import java.io.IOException;
import java.nio.file.Files;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * AUTH-04 처음 가입한 사용자는 이용약관과 개인정보 처리방침 두 버전에만 동의한다. 나이 확인과 AI 처리 안내 버전은 받지도 요구하지도
 * 않는다(AUTH-05 결번). {@code GET /app-config}의 {@code agreements}, {@code POST /me/agreements}, {@code GET /me}의
 * {@code agreements} . 지금 버전은 서버
 * 설정의 약관·처리방침 {@code 2026-10-01}이다.
 */
class Auth04TwoVersionsTest extends AcceptanceTest {

    private static final String VERSION = "2026-10-01";

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "AUTH-04 V1 GET /app-config → agreements의 키가 termsVersion, privacyVersion 둘뿐이다(aiProcessingVersion 키 없음)")
    void appConfigHasTwoVersions() {
        JsonNode agreements =
                expectJson(api().get().uri("/app-config").exchange(), 200).get("agreements");

        assertThat(keys(agreements)).containsExactlyInAnyOrder("termsVersion", "privacyVersion");
        assertThat(agreements.has("aiProcessingVersion")).isFalse();
        assertThat(agreements.get("termsVersion").asString()).isEqualTo("2026-10-01");
        assertThat(agreements.get("privacyVersion").asString()).isEqualTo("2026-10-01");
    }

    @Test
    @DisplayName(
            "AUTH-04 V2 가입 3분 5초 뒤 두 버전만 보냄 → 200, 키 agreedAt·termsVersion·privacyVersion 셋뿐, agreedAt \"2026-11-02T00:03:05Z\", GET /me와 같다 / 대조군: ageConfirmed false·aiProcessingVersion \"2026-01-01\"을 더함 → 200 같은 셋 / 대조군: TestFlight 옛 빌드 본문 → 200 같은 셋")
    void confirmTwoVersions() {
        TestUser user = signUp();
        clock().advance(Duration.ofMinutes(3).plusSeconds(5).plusMillis(700));

        JsonNode body = expectJson(confirm(user, Map.of("termsVersion", VERSION, "privacyVersion", VERSION)), 200);

        assertThat(keys(body)).containsExactlyInAnyOrder("agreedAt", "termsVersion", "privacyVersion");
        assertThat(body.get("agreedAt").asString()).isEqualTo("2026-11-02T00:03:05Z");
        assertThat(body.get("termsVersion").asString()).isEqualTo("2026-10-01");
        assertThat(body.get("privacyVersion").asString()).isEqualTo("2026-10-01");
        assertThat(me(user).get("agreements")).isEqualTo(body);

        TestUser ignoredFields = signUp();
        JsonNode ignored = expectJson(
                confirm(
                        ignoredFields,
                        Map.of(
                                "termsVersion",
                                VERSION,
                                "privacyVersion",
                                VERSION,
                                "ageConfirmed",
                                false,
                                "aiProcessingVersion",
                                "2026-01-01")),
                200);
        assertThat(keys(ignored)).containsExactlyInAnyOrder("agreedAt", "termsVersion", "privacyVersion");

        TestUser oldBuild = signUp();
        JsonNode old = expectJson(
                confirm(
                        oldBuild,
                        Map.of(
                                "ageConfirmed",
                                true,
                                "termsVersion",
                                VERSION,
                                "privacyVersion",
                                VERSION,
                                "aiProcessingVersion",
                                "2026-11-13")),
                200);
        assertThat(keys(old)).containsExactlyInAnyOrder("agreedAt", "termsVersion", "privacyVersion");
    }

    @Test
    @DisplayName(
            "AUTH-04 V3 약관 버전 없음·처리방침 버전 없음·약관 버전 다름·처리방침 버전 다름 → 모두 422 VALIDATION_FAILED, details.fields에 틀린 칸 하나만, GET /me의 agreements null, 행 0개")
    void rejectWrongVersion() {
        expectRejected(Map.of("privacyVersion", VERSION), "termsVersion");
        expectRejected(Map.of("termsVersion", VERSION), "privacyVersion");
        expectRejected(Map.of("termsVersion", "2026-09-01", "privacyVersion", VERSION), "termsVersion");
        expectRejected(Map.of("termsVersion", VERSION, "privacyVersion", "2026-12-01"), "privacyVersion");
    }

    @Test
    @DisplayName("AUTH-04 V6 토큰 없음, 발급하지 않은 토큰으로 두 버전 확인 → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/me/agreements")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("termsVersion", VERSION, "privacyVersion", VERSION))
                        .exchange());
    }

    @Test
    @DisplayName(
            "AUTH-05 V20 /app-config의 agreements, POST /me/agreements 200 응답, GET /me의 agreements → aiProcessingVersion 키 없음, openapi.yaml에 aiProcessingVersion 0번 / 대조군: termsVersion은 셋 모두에 있음")
    void noAiProcessingVersionAnywhere() throws IOException {
        JsonNode appConfig =
                expectJson(api().get().uri("/app-config").exchange(), 200).get("agreements");
        TestUser user = signUp();
        JsonNode confirmed = expectJson(confirm(user, Map.of("termsVersion", VERSION, "privacyVersion", VERSION)), 200);
        JsonNode me = me(user).get("agreements");

        for (JsonNode agreements : List.of(appConfig, confirmed, me)) {
            assertThat(agreements.has("aiProcessingVersion")).isFalse();
            assertThat(agreements.has("termsVersion")).isTrue();
        }
        assertThat(Files.readString(OpenApiSchemas.FILE)).doesNotContain("aiProcessingVersion");
    }

    @Test
    @DisplayName("AUTH-04 V21 같은 사용자가 같은 두 버전으로 동시에 2번 → 둘 다 200, 그 사용자의 행 2개, 두 행의 agreed_at은 고정 시계의 시각")
    void concurrentConfirms() {
        AgreementRows rows = new AgreementRows(dataSource);
        for (int round = 0; round < 3; round++) {
            TestUser user = signUp();
            String at = "회차 " + round;

            List<ApiResponse> responses = Concurrently.run(
                    2, i -> ApiResponse.of(confirm(user, Map.of("termsVersion", VERSION, "privacyVersion", VERSION))));

            assertThat(responses).extracting(ApiResponse::status).as(at).containsExactly(200, 200);
            assertThat(rows.countOf(user.id())).as(at + " 행 수").isEqualTo(2);
            assertThat(rows.agreedAtOf(user.id()))
                    .as(at + " agreed_at")
                    .containsExactly(Instant.parse("2026-11-02T00:00:00Z"), Instant.parse("2026-11-02T00:00:00Z"));
        }
    }

    private void expectRejected(Map<String, Object> body, String wrongField) {
        TestUser user = signUp();

        JsonNode error = expectError(confirm(user, body), 422, "VALIDATION_FAILED");

        assertThat(keys(error.path("details").path("fields"))).as(wrongField).containsExactly(wrongField);
        assertThat(me(user).get("agreements").isNull()).as(wrongField).isTrue();
        assertThat(new AgreementRows(dataSource).countOf(user.id()))
                .as(wrongField)
                .isEqualTo(0);
    }

    private static List<String> keys(JsonNode node) {
        return node.properties().stream().map(Map.Entry::getKey).toList();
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
