package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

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
 * SET-02 알림 미리보기 숨김. {@code PATCH /me/settings}의 {@code hidePreview}(docs/dev/api/settings.md).
 * 숨김을 켠 알림의 문구("오늘의 문장이 도착했어요")는 reminder(RVW-02) 인수 테스트가 본다.
 */
class Set02HidePreviewTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("SET-02 hidePreview true를 보내면 → 200, GET /me에 켜짐, 알림 설정은 그대로. 다시 false를 보내면 꺼짐")
	void toggleHidePreview() {
		TestUser user = signUp();
		patch(user, Map.of("reviewEnabled", true, "reviewTime", "22:30")).expectStatus().isOk();

		patch(user, Map.of("hidePreview", true)).expectStatus().isOk();

		JsonNode settings = settings(user);
		assertThat(settings.get("hidePreview").asBoolean()).isTrue();
		assertThat(settings.get("reviewEnabled").asBoolean()).isTrue();
		assertThat(settings.get("reviewTime").asString()).isEqualTo("22:30");

		patch(user, Map.of("hidePreview", false)).expectStatus().isOk();

		assertThat(settings(user).get("hidePreview").asBoolean()).isFalse();
	}

	private static RestTestClient.ResponseSpec patch(TestUser user, Map<String, Object> body) {
		return user.api().patch().uri("/me/settings").contentType(MediaType.APPLICATION_JSON).body(body).exchange();
	}

	private static JsonNode settings(TestUser user) {
		return expectJson(user.api().get().uri("/me").exchange(), 200).get("settings");
	}

}
