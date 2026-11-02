package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.HashMap;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * AUTH-04 첫 가입 뒤 나이 확인·약관 고지. {@code POST /me/agreements}와 {@code GET /me}의 {@code agreements}
 * (docs/dev/api/settings.md).
 */
class Auth04AgreementsTest extends AcceptanceTest {

	private static final String TERMS = "2026-10-01";

	private static final String PRIVACY = "2026-10-15";

	@Tag("pending")
	@Test
	@DisplayName("AUTH-04 처음 가입한 계정은 → GET /me의 agreements가 null(앱이 고지 화면부터 보여 준다)")
	void newAccountHasNoAgreements() {
		TestUser user = signUp();

		JsonNode me = expectJson(user.api().get().uri("/me").exchange(), 200);

		assertThat(me.has("agreements")).as("값이 없어도 키는 내려준다").isTrue();
		assertThat(me.get("agreements").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-04 만 14세 이상을 확인하면 → 200, 서버 시각 ageConfirmedAt과 약관·처리방침 버전, GET /me에도 같은 값")
	void confirmRecordsTimeAndVersions() {
		TestUser user = signUp();
		clock().advance(Duration.ofMinutes(3).plusSeconds(5));

		JsonNode body = expectJson(agree(user, Map.of("ageConfirmed", true, "termsVersion", TERMS,
				"privacyVersion", PRIVACY)), 200);

		assertThat(body.get("ageConfirmedAt").asString()).isEqualTo("2026-11-02T00:03:05Z");
		assertThat(body.get("termsVersion").asString()).isEqualTo(TERMS);
		assertThat(body.get("privacyVersion").asString()).isEqualTo(PRIVACY);
		assertThat(expectJson(user.api().get().uri("/me").exchange(), 200).get("agreements")).isEqualTo(body);
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-04 ageConfirmed가 false면 → 422 VALIDATION_FAILED, 기록되지 않는다(agreements null)")
	void ageNotConfirmed() {
		TestUser user = signUp();

		expectError(agree(user, Map.of("ageConfirmed", false, "termsVersion", TERMS, "privacyVersion", PRIVACY)), 422,
				"VALIDATION_FAILED");

		assertThat(expectJson(user.api().get().uri("/me").exchange(), 200).get("agreements").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-04 ageConfirmed가 없으면 → 422 VALIDATION_FAILED, 기록되지 않는다(agreements null)")
	void ageConfirmedMissing() {
		TestUser user = signUp();

		expectError(agree(user, Map.of("termsVersion", TERMS, "privacyVersion", PRIVACY)), 422, "VALIDATION_FAILED");

		assertThat(expectJson(user.api().get().uri("/me").exchange(), 200).get("agreements").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-04 termsVersion이나 privacyVersion이 없으면 → 422 VALIDATION_FAILED, 기록되지 않는다(agreements null)")
	void versionMissing() {
		TestUser user = signUp();
		Map<String, Object> noTerms = new HashMap<>(Map.of("ageConfirmed", true, "privacyVersion", PRIVACY));
		Map<String, Object> noPrivacy = new HashMap<>(Map.of("ageConfirmed", true, "termsVersion", TERMS));

		expectError(agree(user, noTerms), 422, "VALIDATION_FAILED");
		expectError(agree(user, noPrivacy), 422, "VALIDATION_FAILED");

		assertThat(expectJson(user.api().get().uri("/me").exchange(), 200).get("agreements").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-04 약관만 바뀌어 새 버전으로 다시 부르면 → 200, GET /me는 새 약관 버전, 그대로인 처리방침 버전, 새 확인 시각")
	void newVersionCanBeRecordedAgain() {
		TestUser user = signUp();
		expectJson(agree(user, Map.of("ageConfirmed", true, "termsVersion", TERMS, "privacyVersion", PRIVACY)), 200);
		clock().advance(Duration.ofDays(40));
		TestUser later = signUp(user.identity()); // 40일 지나 처음 토큰은 만료됐다. 같은 계정으로 다시 로그인

		expectJson(agree(later, Map.of("ageConfirmed", true, "termsVersion", "2026-12-01", "privacyVersion", PRIVACY)),
				200);

		JsonNode agreements = expectJson(later.api().get().uri("/me").exchange(), 200).get("agreements");
		assertThat(agreements.get("termsVersion").asString()).isEqualTo("2026-12-01");
		assertThat(agreements.get("privacyVersion").asString()).isEqualTo(PRIVACY);
		assertThat(agreements.get("ageConfirmedAt").asString()).isEqualTo("2026-12-12T00:00:00Z");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-04 POST /me/agreements를 로그인하지 않고 부르면 → 401 UNAUTHORIZED")
	void agreementsRequireLogin() {
		expectLoginRequired(api(), c -> c.post()
			.uri("/me/agreements")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("ageConfirmed", true, "termsVersion", TERMS, "privacyVersion", PRIVACY))
			.exchange());
	}

	private static RestTestClient.ResponseSpec agree(TestUser user, Map<String, Object> body) {
		return user.api().post().uri("/me/agreements").contentType(MediaType.APPLICATION_JSON).body(body).exchange();
	}

}
