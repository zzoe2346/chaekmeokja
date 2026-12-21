package com.chaekmeokja.acceptance.appconfig;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * 로딩 돌림표 지연 설정({@code chaekmeokja.policies.loading-indicator-delay-ms})을 기본 1000이 아닌 2500으로 바꾼
 * 컨텍스트에서 {@code GET /app-config}의 {@code loadingIndicatorDelayMs}가 2500을 따른다. 기본 컨텍스트는
 * {@link LoadingIndicatorDelayTest}. 컨텍스트가 하나 더 뜨므로 연결 풀을 작게 두고 쉬는 연결을 남기지 않는다.
 */
@TestPropertySource(
        properties = {
            "chaekmeokja.policies.loading-indicator-delay-ms=2500",
            "spring.datasource.hikari.maximum-pool-size=2",
            "spring.datasource.hikari.minimum-idle=0",
            "spring.datasource.hikari.idle-timeout=10000"
        })
class LoadingIndicatorDelayConfiguredTest extends AcceptanceTest {

    private static final String DELAY_KEY = "chaekmeokja.policies.loading-indicator-delay-ms";

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "SEO-217 설정 loading-indicator-delay-ms를 2500으로 바꾸면 → GET /app-config loadingIndicatorDelayMs 정수 2500 / 대조: 같은 응답의 reviewPollMs 2000, feelingMemoMaxLength 500 그대로")
    void settingDrivesAppConfig() {
        assertThat(environment.getProperty(DELAY_KEY, Integer.class))
                .as(DELAY_KEY)
                .isEqualTo(2500);

        JsonNode policies =
                expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");

        assertThat(policies.has("loadingIndicatorDelayMs"))
                .as("policies.loadingIndicatorDelayMs")
                .isTrue();
        assertThat(policies.get("loadingIndicatorDelayMs").isInt()).as("정수").isTrue();
        assertThat(policies.get("loadingIndicatorDelayMs").asInt()).isEqualTo(2500);

        assertThat(policies.get("reviewPollMs").asInt())
                .as("policies.reviewPollMs")
                .isEqualTo(2000);
        assertThat(policies.get("feelingMemoMaxLength").asInt())
                .as("policies.feelingMemoMaxLength")
                .isEqualTo(500);
    }
}
