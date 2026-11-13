package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * AUTH-05 사용자는 문장이 제3자 AI로 가기 전에 업체와 목적을 보고 따로 동의한다. {@code GET /app-config}의
 * {@code agreements.aiProcessingVersion}, {@code POST /me/agreements}의 네 번째 칸, {@code GET /me}의 {@code agreements}
 * (docs/work/2026-11-13-user-ai-consent/spec.md). 지금 버전은 서버 설정의 약관·처리방침 {@code 2026-10-01},
 * AI 처리 안내 {@code 2026-11-13}이다.
 */
class Auth05AiProcessingAgreementTest extends AcceptanceTest {

	private static final String VERSION = "2026-10-01";

	private static final String AI_VERSION = "2026-11-13";

	private static final String AI_MESSAGE = "AI 처리 안내가 바뀌었어요. 다시 확인해 주세요";

	private static final Path CONVENTIONS = Path.of("../docs/common/conventions.md");

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("AUTH-05 V1 GET /app-config → agreements.aiProcessingVersion \"2026-11-13\", agreements가 conventions.md 예시와 같다")
	void appConfigHasAiProcessingVersion() throws IOException {
		JsonNode agreements = expectJson(api().get().uri("/app-config").exchange(), 200).get("agreements");

		assertThat(agreements.path("aiProcessingVersion").asString()).isEqualTo("2026-11-13");
		assertThat(agreements).isEqualTo(documentedAppConfig().get("agreements"));
	}

	@Test
	@DisplayName("AUTH-05 V2 가입 직후 네 칸 모두 맞게 확인 → 200, aiProcessingVersion \"2026-11-13\", GET /me의 agreements와 같다 / 대조군: 세 칸만 → 422, details.fields에 aiProcessingVersion만, agreements null")
	void confirmFourFields() {
		TestUser user = signUp();

		JsonNode rejected = expectError(confirm(user, Map.of("ageConfirmed", true, "termsVersion", VERSION,
				"privacyVersion", VERSION)), 422, "VALIDATION_FAILED");
		assertThat(fieldNames(rejected)).containsExactly("aiProcessingVersion");
		assertThat(me(user).get("agreements").isNull()).isTrue();

		clock().advance(Duration.ofMinutes(3).plusSeconds(5).plusMillis(700));
		JsonNode body = expectJson(confirm(user, Map.of("ageConfirmed", true, "termsVersion", VERSION,
				"privacyVersion", VERSION, "aiProcessingVersion", AI_VERSION)), 200);

		assertThat(body.get("aiProcessingVersion").asString()).isEqualTo("2026-11-13");
		assertThat(body.get("termsVersion").asString()).isEqualTo("2026-10-01");
		assertThat(body.get("privacyVersion").asString()).isEqualTo("2026-10-01");
		assertThat(body.get("ageConfirmedAt").asString()).isEqualTo("2026-11-02T00:03:05Z");
		assertThat(me(user).get("agreements")).isEqualTo(body);
	}

	@Test
	@DisplayName("AUTH-05 V3 aiProcessingVersion만 \"2026-10-01\" → 422 VALIDATION_FAILED, details.fields.aiProcessingVersion 문구, 다른 칸 없음, user_agreements 행 0개 / null → 같은 422")
	void aiProcessingVersionDiffersOrNull() {
		TestUser user = signUp();
		AgreementRows rows = new AgreementRows(dataSource);

		JsonNode differs = expectError(confirm(user, Map.of("ageConfirmed", true, "termsVersion", VERSION,
				"privacyVersion", VERSION, "aiProcessingVersion", "2026-10-01")), 422, "VALIDATION_FAILED");
		assertThat(fieldNames(differs)).containsExactly("aiProcessingVersion");
		assertThat(differs.path("details").path("fields").path("aiProcessingVersion").asString())
			.isEqualTo("AI 처리 안내가 바뀌었어요. 다시 확인해 주세요");
		assertThat(rows.countOf(user.id())).isEqualTo(0);

		Map<String, Object> nullAi = new HashMap<>();
		nullAi.put("ageConfirmed", true);
		nullAi.put("termsVersion", VERSION);
		nullAi.put("privacyVersion", VERSION);
		nullAi.put("aiProcessingVersion", null);
		JsonNode nulled = expectError(confirm(user, nullAi), 422, "VALIDATION_FAILED");
		assertThat(fieldNames(nulled)).containsExactly("aiProcessingVersion");
		assertThat(nulled.path("details").path("fields").path("aiProcessingVersion").asString()).isEqualTo(AI_MESSAGE);
		assertThat(rows.countOf(user.id())).isEqualTo(0);
	}

	@Test
	@DisplayName("AUTH-05 V5 이 기능 전 기록(ai_processing_version 빈 행)만 → GET /me의 aiProcessingVersion 키가 있고 null, 나머지는 그 행의 값 / 네 칸으로 다시 확인 → \"2026-11-13\", ageConfirmedAt이 옛 행보다 뒤")
	void legacyRowWithoutAiProcessing() {
		TestUser user = signUp();
		Instant before = Instant.parse("2026-10-15T00:00:00Z");
		new AgreementRows(dataSource).insertBeforeAiProcessing(user.id(), "2026-10-01", "2026-10-01", before);

		JsonNode legacy = me(user).get("agreements");
		assertThat(legacy.has("aiProcessingVersion")).isTrue();
		assertThat(legacy.get("aiProcessingVersion").isNull()).isTrue();
		assertThat(legacy.get("termsVersion").asString()).isEqualTo("2026-10-01");
		assertThat(legacy.get("privacyVersion").asString()).isEqualTo("2026-10-01");
		assertThat(Instant.parse(legacy.get("ageConfirmedAt").asString())).isEqualTo(before);

		expectJson(confirm(user, Map.of("ageConfirmed", true, "termsVersion", VERSION, "privacyVersion", VERSION,
				"aiProcessingVersion", AI_VERSION)), 200);

		JsonNode renewed = me(user).get("agreements");
		assertThat(renewed.get("aiProcessingVersion").asString()).isEqualTo("2026-11-13");
		assertThat(Instant.parse(renewed.get("ageConfirmedAt").asString())).isAfter(before);
	}

	@Test
	@DisplayName("AUTH-04 V6 세 버전이 모두 맞고 ageConfirmed가 false → 422 VALIDATION_FAILED, details.fields에 ageConfirmed만, agreements는 null")
	void ageNotConfirmedWithAllVersions() {
		TestUser user = signUp();

		JsonNode error = expectError(confirm(user, Map.of("ageConfirmed", false, "termsVersion", VERSION,
				"privacyVersion", VERSION, "aiProcessingVersion", AI_VERSION)), 422, "VALIDATION_FAILED");

		assertThat(fieldNames(error)).containsExactly("ageConfirmed");
		assertThat(me(user).get("agreements").isNull()).isTrue();
	}

	@Test
	@DisplayName("AUTH-05 V7 토큰 없음·발급하지 않은 토큰으로 네 칸 확인 → 401 UNAUTHORIZED")
	void loginRequired() {
		expectLoginRequired(api(), c -> c.post()
			.uri("/me/agreements")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("ageConfirmed", true, "termsVersion", VERSION, "privacyVersion", VERSION,
					"aiProcessingVersion", AI_VERSION))
			.exchange());
	}

	private static List<String> fieldNames(JsonNode error) {
		return error.path("details").path("fields").properties().stream().map(Map.Entry::getKey).toList();
	}

	private JsonNode me(TestUser user) {
		return expectJson(user.api().get().uri("/me").exchange(), 200);
	}

	private static RestTestClient.ResponseSpec confirm(TestUser user, Map<String, Object> body) {
		return user.api().post().uri("/me/agreements").contentType(MediaType.APPLICATION_JSON).body(body).exchange();
	}

	/** conventions.md "GET /app-config"의 JSON 예시. 앱이 비교하는 버전의 기준이 이 문서라 서버 응답과 같아야 한다 */
	private static JsonNode documentedAppConfig() throws IOException {
		String doc = Files.readString(CONVENTIONS);
		String section = doc.substring(doc.indexOf("### GET /app-config"));
		int start = section.indexOf("```json") + "```json".length();
		return JsonMapper.builder().build().readTree(section.substring(start, section.indexOf("```", start)));
	}

}
