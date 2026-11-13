package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 기본 설정의 해보기 정책 값을 앱이 {@code GET /app-config}로 받는다(docs/work/2026-11-13-action-cost-guard/spec.md "정책 값",
 * P-ACT-02). 정책 값을 테스트 설정으로 고정하지 않고 기본 설정({@code application.yml}) 그대로 본다.
 */
class Act02AppConfigLimitsTest extends AcceptanceTest {

	@Test
	@DisplayName("ACT-02 V2 기본 설정에서 GET /app-config → policies.maxRegenerations 1, maxActionSuggestions 3 그대로")
	void appConfigShowsOneRegeneration() {
		JsonNode policies = expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");

		assertThat(policies.get("maxRegenerations").isInt()).isTrue();
		assertThat(policies.get("maxRegenerations").asInt()).isEqualTo(1);
		assertThat(policies.get("maxActionSuggestions").isInt()).isTrue();
		assertThat(policies.get("maxActionSuggestions").asInt()).isEqualTo(3);
	}

}
