package com.chaekmeokja.acceptance.appconfig;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import tools.jackson.databind.JsonNode;

/**
 * 앱은 로딩 돌림표를 보이기 전에 기다릴 시간(1000ms)을 {@code GET /app-config}의
 * {@code policies.loadingIndicatorDelayMs}로 받는다. 값은 서버 설정 {@code chaekmeokja.policies.loading-indicator-delay-ms}다.
 * 있던 {@code /app-config} 칸은 그대로다. 설정을 바꾼 컨텍스트는 {@link LoadingIndicatorDelayConfiguredTest}.
 */
class LoadingIndicatorDelayTest extends AcceptanceTest {

    private static final String DELAY_KEY = "chaekmeokja.policies.loading-indicator-delay-ms";

    /** 로딩 돌림표 지연 말고 있던 {@code GET /app-config} policies 칸과 값. 바뀌지 않아야 한다 */
    private static final Map<String, Number> EXISTING_POLICIES = existingPolicies();

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "SEO-217 GET /app-config → policies.loadingIndicatorDelayMs 정수 1000, 설정 loading-indicator-delay-ms 1000과 같다")
    void appConfigShowsLoadingIndicatorDelay() {
        assertThat(environment.getProperty(DELAY_KEY, Integer.class))
                .as(DELAY_KEY)
                .isEqualTo(1000);

        JsonNode policies =
                expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");

        assertThat(policies.has("loadingIndicatorDelayMs"))
                .as("policies.loadingIndicatorDelayMs")
                .isTrue();
        assertThat(policies.get("loadingIndicatorDelayMs").isInt()).as("정수").isTrue();
        assertThat(policies.get("loadingIndicatorDelayMs").asInt()).isEqualTo(1000);
    }

    @Test
    @DisplayName(
            "SEO-217 OpenAPI 문서의 AppConfigResponsePolicies → loadingIndicatorDelayMs가 integer / 실제 GET /app-config 응답이 문서 스키마에 맞는다")
    void openApiDocumentsLoadingIndicatorDelay() {
        JsonNode body = expectJson(api().get().uri("/app-config").exchange(), 200);

        JsonNode documented =
                OpenApiSchemas.document().path("components").path("schemas").path("AppConfigResponsePolicies");
        assertThat(documented.path("properties").has("loadingIndicatorDelayMs"))
                .as("문서의 loadingIndicatorDelayMs")
                .isTrue();
        assertThat(documented
                        .path("properties")
                        .path("loadingIndicatorDelayMs")
                        .path("type")
                        .toString())
                .contains("\"integer\"");
        assertThat(body.get("policies").has("loadingIndicatorDelayMs"))
                .as("응답의 loadingIndicatorDelayMs")
                .isTrue();
        assertThat(OpenApiSchemas.validate("AppConfigResponse", body)).isEmpty();
    }

    @Test
    @DisplayName(
            "SEO-217 GET /app-config → 있던 policies 21칸의 값이 그대로이고 더해진 칸은 loadingIndicatorDelayMs 하나 / agreements·minSupportedVersion·latestVersion·updateMessage 그대로")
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
        policies.put("feelingMemoMaxLength", 500);
        policies.put("photoClientOcrMaxBytes", 262144);
        policies.put("photoClientOcrMaxLines", 300);
        policies.put("photoClientOcrMaxWordsPerLine", 120);
        policies.put("photoClientOcrMaxLineChars", 500);
        return policies;
    }
}
