package com.chaekmeokja.common.api;

import static org.assertj.core.api.Assertions.assertThat;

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

    /** 앱이 받는 정책 값과 동의 버전. 기준은 {@code application.yml}의 {@code chaekmeokja.policies}·{@code agreements}이고, 바꾸면 이 값도 같이 고친다. */
    private static final String EXPECTED = """
		{
		  "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" },
		  "policies": {
		    "maxPhotosPerSession": 50, "blurWarnBelow": 0.3,
		    "manualTextMaxLength": 1000,
		    "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
		    "loadingIndicatorDelayMs": 1000,
		    "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200,
		    "bookTitleMaxLength": 100, "bookAuthorMaxLength": 100, "reviewManualTextsMax": 10,
		    "highlightEditMaxLength": 1000, "feelingMemoMaxLength": 500,
		    "photoClientOcrMaxBytes": 262144, "photoClientOcrMaxLines": 300, "photoClientOcrMaxWordsPerLine": 120,
		    "photoClientOcrMaxLineChars": 500
		  }
		}
		""";

    @LocalServerPort
    int port;

    @Test
    @DisplayName("GET /v1/app-config는 인증 없이 정해 둔 policies 값과 버전 필드를 돌려준다")
    void returnsDocumentedPolicies() {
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

        JsonNode expected = json.readTree(EXPECTED);
        assertThat(actual.get("policies")).isEqualTo(expected.get("policies"));
        assertThat(actual.get("agreements")).isEqualTo(expected.get("agreements"));
        assertThat(actual.get("agreements").get("termsVersion").asString())
                .as("AUTH-04 지금 약관 버전")
                .isEqualTo("2026-10-01");
        assertThat(actual.get("agreements").get("privacyVersion").asString()).isEqualTo("2026-10-01");
        assertThat(actual.get("policies").get("reviewTimeStepMinutes").asInt())
                .as("SET-01 알림 시각 단위(분)")
                .isEqualTo(30);
        assertThat(actual.get("policies").get("deletionReasonMaxLength").asInt())
                .as("SET-05 삭제 사유 최대 길이")
                .isEqualTo(200);
        assertThat(actual.get("policies").get("bookTitleMaxLength").asInt())
                .as("LIB-03 책 제목 최대 길이")
                .isEqualTo(100);
        assertThat(actual.get("policies").get("bookAuthorMaxLength").asInt())
                .as("LIB-03 저자 최대 길이")
                .isEqualTo(100);
        assertThat(actual.get("minSupportedVersion").asString()).isEqualTo("1.0.0");
        assertThat(actual.get("latestVersion").asString()).isNotBlank();
        assertThat(actual.has("updateMessage")).as("값이 없어도 키는 내려준다").isTrue();
        assertThat(actual.get("updateMessage").isNull())
                .as("설정이 없으면 null(빈 문자열 아님)")
                .isTrue();
    }
}
