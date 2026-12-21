package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 앱이 받는 두 문장 글자 상한이 1000자 하나이고, 해보기 상한(actionContentMaxLength)은 해보기와 함께 빠졌다
 * ({@code GET /app-config}).
 */
class My05AppConfigLimit1000Test extends AcceptanceTest {

    @Test
    @DisplayName(
            "MY-05 P-REV-04 V29 GET /app-config → policies.manualTextMaxLength 1000, highlightEditMaxLength 1000, actionContentMaxLength 없음")
    void appConfigShowsOneTextLimit() {
        JsonNode policies =
                expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");

        assertThat(policies.get("manualTextMaxLength").isInt()).isTrue();
        assertThat(policies.get("manualTextMaxLength").asInt()).isEqualTo(1000);
        assertThat(policies.get("highlightEditMaxLength").isInt()).isTrue();
        assertThat(policies.get("highlightEditMaxLength").asInt()).isEqualTo(1000);
        assertThat(policies.has("actionContentMaxLength")).isFalse();
    }
}
