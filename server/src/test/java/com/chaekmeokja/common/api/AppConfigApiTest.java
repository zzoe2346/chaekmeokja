package com.chaekmeokja.common.api;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import com.chaekmeokja.TestcontainersConfiguration;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Import(TestcontainersConfiguration.class)
class AppConfigApiTest {

	private static final Path CONVENTIONS = Path.of("../docs/common/conventions.md");

	@LocalServerPort
	int port;

	@Test
	@DisplayName("GET /v1/app-config는 인증 없이 conventions.md 예시와 같은 policies 값과 버전 필드를 돌려준다")
	void returnsDocumentedPolicies() throws IOException {
		byte[] body = RestTestClient.bindToServer()
			.baseUrl("http://localhost:" + port)
			.build()
			.get()
			.uri("/v1/app-config")
			.exchange()
			.expectStatus()
			.isOk()
			.expectBody()
			.returnResult()
			.getResponseBody();

		JsonMapper json = JsonMapper.builder().build();
		JsonNode actual = json.readTree(body);

		assertThat(actual.get("policies")).isEqualTo(documentedExample(json).get("policies"));
		assertThat(actual.get("agreements")).isEqualTo(documentedExample(json).get("agreements"));
		assertThat(actual.get("agreements").get("termsVersion").asString()).as("AUTH-04 지금 약관 버전").isEqualTo("2026-10-01");
		assertThat(actual.get("agreements").get("privacyVersion").asString()).isEqualTo("2026-10-01");
		assertThat(actual.get("policies").get("reviewTimeStepMinutes").asInt()).as("SET-01 알림 시각 단위(분)").isEqualTo(30);
		assertThat(actual.get("policies").get("deletionReasonMaxLength").asInt()).as("SET-05 삭제 사유 최대 길이").isEqualTo(200);
		assertThat(actual.get("policies").get("bookTitleMaxLength").asInt()).as("LIB-03 책 제목 최대 길이").isEqualTo(100);
		assertThat(actual.get("policies").get("bookAuthorMaxLength").asInt()).as("LIB-03 저자 최대 길이").isEqualTo(100);
		assertThat(actual.get("policies").get("bookDetailShortSessionSeconds").asInt()).as("QA10-10 짧은 독서 기록 기준(초)").isEqualTo(60);
		assertThat(actual.get("minSupportedVersion").asString()).isEqualTo("1.0.0");
		assertThat(actual.get("latestVersion").asString()).isNotBlank();
		assertThat(actual.has("updateMessage")).as("값이 없어도 키는 내려준다").isTrue();
		assertThat(actual.get("updateMessage").isNull()).as("설정이 없으면 null(빈 문자열 아님)").isTrue();
	}

	/** conventions.md "GET /app-config"의 JSON 예시. 정책 값의 기준이 이 문서라서 문서와 설정이 어긋나면 실패한다. */
	private static JsonNode documentedExample(JsonMapper json) throws IOException {
		String doc = Files.readString(CONVENTIONS);
		String section = doc.substring(doc.indexOf("### GET /app-config"));
		int start = section.indexOf("```json") + "```json".length();
		return json.readTree(section.substring(start, section.indexOf("```", start)));
	}

}
