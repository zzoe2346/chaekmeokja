package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * AI 처리 안내를 바꾼 뒤(설정 {@code chaekmeokja.app.ai-processing-version}이 {@code 2026-12-01}), 옛 안내
 * {@code 2026-11-13}으로 동의했던 사용자가 다시 확인하는 장면(AUTH-05, docs/work/2026-11-13-user-ai-consent/spec.md V4).
 * 약관·처리방침 버전은 기본 설정 {@code 2026-10-01} 그대로다.
 * <p>
 * 설정이 다른 서버라 컨텍스트가 하나 더 뜬다. 연결 풀을 작게 두고 쉬는 연결을 남기지 않는다
 * (docs/dev/testing.md "컨텍스트는 설정마다 하나씩 캐시된다"). 옛 안내 버전의 기록은 API로 만들 수 없어(서버가 지금 버전만 받는다)
 * {@link AgreementRows}로 DB에 넣는다.
 */
@TestPropertySource(properties = { "chaekmeokja.app.ai-processing-version=2026-12-01",
		"spring.datasource.hikari.maximum-pool-size=1", "spring.datasource.hikari.minimum-idle=0",
		"spring.datasource.hikari.idle-timeout=10000" })
class Auth05AiVersionChangeTest extends AcceptanceTest {

	private static final String VERSION = "2026-10-01";

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("AUTH-05 V4 \"2026-11-13\"으로 동의한 사용자, 설정이 \"2026-12-01\"인 서버 → \"2026-11-13\" 확인은 422 / \"2026-12-01\"이면 200, GET /me \"2026-12-01\", 행 2개, 첫 행은 \"2026-11-13\" 그대로")
	void reconfirmAfterAiVersionChange() {
		TestUser user = signUp();
		AgreementRows rows = new AgreementRows(dataSource);
		rows.insertWithAiProcessing(user.id(), VERSION, VERSION, "2026-11-13", Instant.parse("2026-11-01T00:00:00Z"));

		expectError(confirm(user, "2026-11-13"), 422, "VALIDATION_FAILED");
		JsonNode body = expectJson(confirm(user, "2026-12-01"), 200);

		JsonNode agreements = me(user).get("agreements");
		assertThat(agreements).isEqualTo(body);
		assertThat(agreements.get("aiProcessingVersion").asString()).isEqualTo("2026-12-01");
		assertThat(rows.countOf(user.id())).as("덮어쓰지 않고 쌓는다").isEqualTo(2);
		assertThat(rows.firstAiProcessingVersion(user.id())).isEqualTo("2026-11-13");
	}

	private JsonNode me(TestUser user) {
		return expectJson(user.api().get().uri("/me").exchange(), 200);
	}

	private static RestTestClient.ResponseSpec confirm(TestUser user, String aiProcessingVersion) {
		return user.api()
			.post()
			.uri("/me/agreements")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("ageConfirmed", true, "termsVersion", VERSION, "privacyVersion", VERSION,
					"aiProcessingVersion", aiProcessingVersion))
			.exchange();
	}

}
