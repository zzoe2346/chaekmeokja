package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import org.springframework.test.context.NestedTestConfiguration;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * 앱이 사진 흐림 경고 기준을 {@code GET /app-config}의 {@code policies.blurWarnBelow}로 받는다. 값은 서버 설정
 * {@code chaekmeokja.policies.blur-warn-below}이고, 설정이 없으면 0.3이다.
 * <p>
 * 대조군 둘:
 * <ul>
 * <li>바깥 클래스: 테스트가 키를 주지 않은 기본 컨텍스트 → 0.3</li>
 * <li>{@link Configured}: 키를 0.42로 준 컨텍스트 → 0.42. 바깥 설정을 물려받지 않고({@code OVERRIDE}) {@link AcceptanceTest}와 이
 * 클래스의 값만 쓴다. 컨텍스트가 하나 더 뜨므로 연결 풀을 작게 둔다(캐시된 컨텍스트마다 풀을 잡는다)</li>
 * </ul>
 * 두 OpenAPI 사본이 바이트가 같은지는 기존 문서 검사가 본다. 여기서는 저장소 문서에 그 칸이 숫자로 있는지만 본다.
 */
class Cap03BlurWarnAppConfigTest extends AcceptanceTest {

    private static final String KEY = "chaekmeokja.policies.blur-warn-below";

    @Test
    @DisplayName(
            "CAP-03 V60 설정 없음 → GET /app-config의 policies.blurWarnBelow가 0.3, openapi.yaml에 blurWarnBelow(숫자) 칸이 있다")
    void defaultBlurWarnBelow() {
        JsonNode body = expectJson(api().get().uri("/app-config").exchange(), 200);
        JsonNode policies = body.get("policies");
        assertThat(policies.has("blurWarnBelow")).isTrue();
        assertThat(policies.get("blurWarnBelow").isNumber()).isTrue();
        assertThat(policies.get("blurWarnBelow").asDouble()).isEqualTo(0.3);

        JsonNode documented =
                OpenApiSchemas.document().path("components").path("schemas").path("AppConfigResponsePolicies");
        // 필수 여부는 정하지 않는다. 이미 머지된 iOS 테스트가 이 칸 없는 JSON을 읽어서, 서버는 필수가 아닌 칸으로 둔다
        assertThat(documented.path("properties").has("blurWarnBelow")).isTrue();
        assertThat(documented
                        .path("properties")
                        .path("blurWarnBelow")
                        .path("type")
                        .toString())
                .contains("\"number\"");
        assertThat(OpenApiSchemas.validate("AppConfigResponse", body)).isEmpty();
    }

    @Nested
    @NestedTestConfiguration(NestedTestConfiguration.EnclosingConfiguration.OVERRIDE)
    // 컨텍스트가 하나 더 떠도 테스트 DB 연결(상한 100)을 쥐고 있지 않게, 쉬는 연결을 남기지 않는다
    @TestPropertySource(
            properties = {
                KEY + "=0.42",
                "spring.datasource.hikari.maximum-pool-size=1",
                "spring.datasource.hikari.minimum-idle=0",
                "spring.datasource.hikari.idle-timeout=10000"
            })
    class Configured extends AcceptanceTest {

        @Autowired
        private Environment environment;

        @Test
        @DisplayName("CAP-03 V60 테스트 설정 0.42 → GET /app-config의 policies.blurWarnBelow가 0.42")
        void configuredBlurWarnBelow() {
            assertThat(environment.getProperty(KEY, Double.class)).as(KEY).isEqualTo(0.42);

            JsonNode policies =
                    expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");
            assertThat(policies.has("blurWarnBelow")).isTrue();
            assertThat(policies.get("blurWarnBelow").isNumber()).isTrue();
            assertThat(policies.get("blurWarnBelow").asDouble()).isEqualTo(0.42);
        }
    }
}
