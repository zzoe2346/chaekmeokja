package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import tools.jackson.databind.JsonNode;

/**
 * 앱이 고친 글 길이 한도를 {@code GET /app-config}로 받는다(docs/work/2026-11-05-highlight-my-sentences/spec.md "설정",
 * docs/common/conventions.md "앱 설정"). 값은 서버 설정 {@code chaekmeokja.policies.highlight-edit-max-length}와 같다.
 */
class My05EditAppConfigTest extends AcceptanceTest {

	private static final String KEY = "chaekmeokja.policies.highlight-edit-max-length";

	@Autowired
	private Environment environment;

	@Test
	@DisplayName("MY-05 V61 GET /app-config의 highlightEditMaxLength가 설정과 같다")
	void appConfigShowsEditMaxLength() {
		Integer configured = environment.getProperty(KEY, Integer.class);
		assertThat(configured).as(KEY).isIn(1000, 2000);

		JsonNode policies = expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");
		assertThat(policies.has("highlightEditMaxLength")).isTrue();
		assertThat(policies.get("highlightEditMaxLength").isInt()).isTrue();
		assertThat(policies.get("highlightEditMaxLength").asInt()).isEqualTo(configured);
	}

}
