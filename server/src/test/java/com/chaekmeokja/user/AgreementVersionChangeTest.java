package com.chaekmeokja.user;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * 약관을 바꾼 뒤(설정 버전이 {@code 2026-12-01}), 옛 버전으로 확인했던 사용자가 다시 확인하는 장면(AUTH-04).
 * 설정이 다른 서버라 컨텍스트를 따로 띄운다. 옛 버전 기록은 API로 만들 수 없어(서버가 지금 버전만 받는다) DB에 바로 넣는다.
 * 그래서 인수 테스트(acceptance) 밖에 둔다.
 */
@TestPropertySource(properties = { "chaekmeokja.app.terms-version=2026-12-01",
		"chaekmeokja.app.privacy-version=2026-12-01" })
class AgreementVersionChangeTest extends AcceptanceTest {

	@Autowired
	private JdbcTemplate jdbc;

	@Test
	@DisplayName("AUTH-04 약관 버전이 바뀐 뒤 → 옛 버전 확인은 422 VALIDATION_FAILED, 새 버전으로 확인하면 GET /me가 새 기록을 보여 준다")
	void reconfirmAfterVersionChange() {
		TestUser user = signUp();
		insertOldAgreement(user.id());
		assertThat(me(user).get("agreements").get("termsVersion").asString()).isEqualTo("2026-10-01");

		expectError(confirm(user, "2026-10-01"), 422, "VALIDATION_FAILED");
		JsonNode body = expectJson(confirm(user, "2026-12-01"), 200);

		JsonNode agreements = me(user).get("agreements");
		assertThat(agreements).isEqualTo(body);
		assertThat(agreements.get("termsVersion").asString()).isEqualTo("2026-12-01");
		assertThat(agreements.get("privacyVersion").asString()).isEqualTo("2026-12-01");
		assertThat(jdbc.queryForObject("select count(*) from user_agreements a join users u on u.id = a.user_id "
				+ "where u.public_id = ?", Integer.class, user.id())).as("덮어쓰지 않고 쌓는다").isEqualTo(2);
	}

	private void insertOldAgreement(String userPublicId) {
		Timestamp before = Timestamp.from(Instant.parse("2026-10-15T00:00:00Z"));
		jdbc.update("insert into user_agreements (user_id, age_confirmed_at, terms_version, privacy_version, created_at) "
				+ "select id, ?, '2026-10-01', '2026-10-01', ? from users where public_id = ?", before, before,
				userPublicId);
	}

	private JsonNode me(TestUser user) {
		return expectJson(user.api().get().uri("/me").exchange(), 200);
	}

	private static org.springframework.test.web.servlet.client.RestTestClient.ResponseSpec confirm(TestUser user,
			String version) {
		return user.api()
			.post()
			.uri("/me/agreements")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("ageConfirmed", true, "termsVersion", version, "privacyVersion", version,
					"aiProcessingVersion", "2026-11-13"))
			.exchange();
	}

}
