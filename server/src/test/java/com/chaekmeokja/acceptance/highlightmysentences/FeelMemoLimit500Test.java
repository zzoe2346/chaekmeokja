package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import tools.jackson.databind.JsonNode;

/**
 * 한 줄 감상({@code memo}) 상한이 500자이고, 앱은 같은 값을 {@code GET /app-config}의
 * {@code policies.feelingMemoMaxLength}로 받는다. 있던 {@code /app-config} 칸은 그대로다. 설정을 바꾼 컨텍스트는
 * {@link FeelMemoLimitConfiguredTest}.
 */
class FeelMemoLimit500Test extends AcceptanceTest {

    private static final String MEMO_MAX_KEY = "chaekmeokja.policies.feeling-memo-max-length";

    /** 한 줄 감상 상한 말고 있던 {@code GET /app-config} policies 칸과 값. 바뀌지 않아야 한다 */
    private static final Map<String, Number> EXISTING_POLICIES = existingPolicies();

    @Autowired
    private DataSource dataSource;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "SEO-214 memo 501자 → 422 VALIDATION_FAILED, details.fields.memo, 있던 감상 그대로 / 대조: memo 500자 → 200, memo 그대로")
    void memoUpTo500IsSaved() {
        TestUser user = signUp();
        String id = sentence(user, "500자 감상 책", "500자 감상을 남길 문장");
        expectJson(save(user, id, 2, List.of("awe"), "먼저 남긴 감상"), 200);

        JsonNode error = expectError(save(user, id, 2, List.of("awe"), "가".repeat(501)), 422, "VALIDATION_FAILED");
        assertThat(error.path("details").path("fields").path("memo").asString()).isNotBlank();
        JsonNode kept = expectJson(detail(user, id), 200).get("feeling");
        assertThat(kept.get("memo").asString()).isEqualTo("먼저 남긴 감상");
        assertThat(emotions(kept)).containsExactly("awe");

        String max = "나".repeat(500);
        JsonNode saved = expectJson(save(user, id, 2, List.of("awe"), max), 200).get("feeling");
        assertThat(saved.get("memo").asString()).isEqualTo(max);
        assertThat(expectJson(detail(user, id), 200).get("feeling").get("memo").asString())
                .isEqualTo(max);
    }

    @Test
    @DisplayName("SEO-214 GET /app-config → policies.feelingMemoMaxLength 정수 500, 설정 feeling-memo-max-length 500과 같다")
    void appConfigShowsMemoMaxLength() {
        assertThat(environment.getProperty(MEMO_MAX_KEY, Integer.class))
                .as(MEMO_MAX_KEY)
                .isEqualTo(500);

        JsonNode policies =
                expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");

        assertThat(policies.has("feelingMemoMaxLength"))
                .as("policies.feelingMemoMaxLength")
                .isTrue();
        assertThat(policies.get("feelingMemoMaxLength").isInt()).as("정수").isTrue();
        assertThat(policies.get("feelingMemoMaxLength").asInt()).isEqualTo(500);
    }

    @Test
    @DisplayName(
            "SEO-214 OpenAPI 문서의 AppConfigResponsePolicies → feelingMemoMaxLength가 integer / 실제 GET /app-config 응답이 문서 스키마에 맞는다")
    void openApiDocumentsMemoMaxLength() {
        JsonNode body = expectJson(api().get().uri("/app-config").exchange(), 200);

        JsonNode documented =
                OpenApiSchemas.document().path("components").path("schemas").path("AppConfigResponsePolicies");
        assertThat(documented.path("properties").has("feelingMemoMaxLength"))
                .as("문서의 feelingMemoMaxLength")
                .isTrue();
        assertThat(documented
                        .path("properties")
                        .path("feelingMemoMaxLength")
                        .path("type")
                        .toString())
                .contains("\"integer\"");
        assertThat(OpenApiSchemas.validate("AppConfigResponse", body)).isEmpty();
    }

    @Test
    @DisplayName(
            "SEO-214 GET /app-config → 있던 policies 20칸의 값이 그대로이고 더해진 칸은 feelingMemoMaxLength 하나 / agreements·minSupportedVersion·latestVersion·updateMessage 그대로")
    void existingAppConfigFieldsUnchanged() {
        JsonNode body = expectJson(api().get().uri("/app-config").exchange(), 200);
        JsonNode policies = body.get("policies");

        for (Map.Entry<String, Number> entry : EXISTING_POLICIES.entrySet()) {
            String name = entry.getKey();
            assertThat(policies.has(name)).as("policies." + name).isTrue();
            assertThat(policies.get(name).numberValue().doubleValue())
                    .as("policies." + name)
                    .isEqualTo(entry.getValue().doubleValue());
        }
        List<String> names = new ArrayList<>(policies.propertyNames());
        List<String> expectedNames = new ArrayList<>(EXISTING_POLICIES.keySet());
        expectedNames.add("feelingMemoMaxLength");
        // 로딩 돌림표 지연 칸. 이 칸의 판정은 LoadingIndicatorDelayTest
        expectedNames.add("loadingIndicatorDelayMs");
        assertThat(names).containsExactlyInAnyOrderElementsOf(expectedNames);

        assertThat(body.get("agreements").get("termsVersion").asString()).isEqualTo("2026-10-01");
        assertThat(body.get("agreements").get("privacyVersion").asString()).isEqualTo("2026-10-01");
        assertThat(body.get("minSupportedVersion").asString()).isEqualTo("1.0.0");
        assertThat(body.get("latestVersion").asString()).isNotBlank();
        assertThat(body.has("updateMessage")).isTrue();
        assertThat(body.get("updateMessage").isNull()).isTrue();
    }

    private static Map<String, Number> existingPolicies() {
        Map<String, Number> policies = new LinkedHashMap<>();
        policies.put("maxPhotosPerSession", 50);
        policies.put("blurWarnBelow", 0.3);
        policies.put("manualTextMaxLength", 1000);
        policies.put("reviewPollMs", 2000);
        policies.put("localPhotoCacheDays", 30);
        policies.put("localPhotoCacheMB", 500);
        policies.put("reviewTimeStepMinutes", 30);
        policies.put("deletionReasonMaxLength", 200);
        policies.put("bookTitleMaxLength", 100);
        policies.put("bookAuthorMaxLength", 100);
        policies.put("reviewManualTextsMax", 10);
        policies.put("highlightEditMaxLength", 1000);
        policies.put("photoClientOcrMaxBytes", 262144);
        policies.put("photoClientOcrMaxLines", 300);
        policies.put("photoClientOcrMaxWordsPerLine", 120);
        policies.put("photoClientOcrMaxLineChars", 500);
        return policies;
    }

    /** 이 사용자의 새 책·세션에서 이 글 하나를 남기고 그 문장 ID(hl_…) */
    private String sentence(TestUser user, String title, String text) {
        Completed c = MySentenceSetup.complete(
                user, new WorkerResults(dataSource), MySentenceSetup.addBook(user, title), Page.of(text));
        return new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
    }
}
