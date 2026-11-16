package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 앱이 받는 두 문장 글자 상한이 1000자 하나이고, 해보기 상한 200자는 그대로다
 * (docs/work/2026-11-16-ios-qa13-polish/spec.md "정책 값 (18)", V29, docs/common/conventions.md "앱 설정").
 */
class My05AppConfigLimit1000Test extends AcceptanceTest {

	@Test
	@DisplayName("MY-05 P-REV-04 V29 GET /app-config → policies.manualTextMaxLength 1000, highlightEditMaxLength 1000, actionContentMaxLength 200")
	void appConfigShowsOneTextLimit() {
		JsonNode policies = expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");

		assertThat(policies.get("manualTextMaxLength").isInt()).isTrue();
		assertThat(policies.get("manualTextMaxLength").asInt()).isEqualTo(1000);
		assertThat(policies.get("highlightEditMaxLength").isInt()).isTrue();
		assertThat(policies.get("highlightEditMaxLength").asInt()).isEqualTo(1000);
		assertThat(policies.get("actionContentMaxLength").isInt()).isTrue();
		assertThat(policies.get("actionContentMaxLength").asInt()).isEqualTo(200);
	}

}
