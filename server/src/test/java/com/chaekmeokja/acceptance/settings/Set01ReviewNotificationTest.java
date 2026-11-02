package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * SET-01 복습 알림 켜기·끄기·시간. {@code PATCH /me/settings}와 {@code GET /me}의 {@code settings}
 * (docs/dev/api/settings.md). 알림이 실제로 언제 가는지는 reminder(RVW-01) 인수 테스트가 본다.
 */
class Set01ReviewNotificationTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("SET-01 처음 가입한 계정은 → 알림 꺼짐(reviewEnabled false), 시간 21:00, 시간대 Asia/Seoul, 미리보기 숨김 꺼짐")
	void newAccountDefaults() {
		TestUser user = signUp();

		JsonNode settings = settings(user);

		assertThat(settings.get("reviewEnabled").asBoolean()).as("D04").isFalse();
		assertThat(settings.get("reviewTime").asString()).as("P-RVW-01").isEqualTo("21:00");
		assertThat(settings.get("timeZone").asString()).isEqualTo("Asia/Seoul");
		assertThat(settings.get("hidePreview").asBoolean()).isFalse();
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 알림을 켜고 시간을 08:30으로 보내면 → 200, GET /me에 켜짐·08:30, 보내지 않은 칸은 그대로")
	void turnOnWithTime() {
		TestUser user = signUp();

		patch(user, Map.of("reviewEnabled", true, "reviewTime", "08:30")).expectStatus().isOk();

		JsonNode settings = settings(user);
		assertThat(settings.get("reviewEnabled").asBoolean()).isTrue();
		assertThat(settings.get("reviewTime").asString()).isEqualTo("08:30");
		assertThat(settings.get("timeZone").asString()).isEqualTo("Asia/Seoul");
		assertThat(settings.get("hidePreview").asBoolean()).isFalse();
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 켜 둔 알림을 reviewEnabled false만 보내 끄면 → 꺼지고 정해 둔 시간은 남는다")
	void turnOffKeepsTime() {
		TestUser user = signUp();
		patch(user, Map.of("reviewEnabled", true, "reviewTime", "07:00")).expectStatus().isOk();

		patch(user, Map.of("reviewEnabled", false)).expectStatus().isOk();

		JsonNode settings = settings(user);
		assertThat(settings.get("reviewEnabled").asBoolean()).isFalse();
		assertThat(settings.get("reviewTime").asString()).isEqualTo("07:00");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 30분 단위 시간(00:00, 12:00, 23:30)은 → 각각 200, GET /me에 그 시간")
	void thirtyMinuteTimesAccepted() {
		TestUser user = signUp();

		for (String time : List.of("00:00", "12:00", "23:30")) {
			patch(user, Map.of("reviewTime", time)).expectStatus().isOk();
			assertThat(settings(user).get("reviewTime").asString()).isEqualTo(time);
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 30분 단위가 아니거나 없는 시각(08:15, 08:29, 08:31, 23:59, 24:00, 0830)은 → 각각 422 VALIDATION_FAILED, 시간은 그대로")
	void nonThirtyMinuteTimesRejected() {
		TestUser user = signUp();
		patch(user, Map.of("reviewTime", "08:30")).expectStatus().isOk();

		for (String time : List.of("08:15", "08:29", "08:31", "23:59", "24:00", "0830")) {
			expectError(patch(user, Map.of("reviewTime", time)), 422, "VALIDATION_FAILED");
		}

		assertThat(settings(user).get("reviewTime").asString()).isEqualTo("08:30");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 시간대를 America/New_York으로 보내면 → 200, GET /me에 그 시간대, 알림 시간(현지 21:00)은 그대로")
	void changeTimeZone() {
		TestUser user = signUp();

		patch(user, Map.of("timeZone", "America/New_York")).expectStatus().isOk();

		JsonNode settings = settings(user);
		assertThat(settings.get("timeZone").asString()).isEqualTo("America/New_York");
		assertThat(settings.get("reviewTime").asString()).isEqualTo("21:00");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 없는 시간대(Mars/Olympus)는 → 422 VALIDATION_FAILED, 시간대는 그대로")
	void unknownTimeZoneRejected() {
		TestUser user = signUp();

		expectError(patch(user, Map.of("timeZone", "Mars/Olympus")), 422, "VALIDATION_FAILED");

		assertThat(settings(user).get("timeZone").asString()).isEqualTo("Asia/Seoul");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 칸 하나씩 보내는 PATCH 4개가 동시에 오면 → 모두 200, 네 칸이 다 바뀐다(서로 덮어쓰지 않는다, 사용자 10명으로 반복)")
	void concurrentPartialUpdatesDoNotOverwriteEachOther() {
		List<Map<String, Object>> bodies = List.of(Map.of("reviewEnabled", true), Map.of("reviewTime", "06:30"),
				Map.of("timeZone", "Europe/London"), Map.of("hidePreview", true));

		// 한 번은 우연히 차례로 처리될 수 있어, 새 사용자로 여러 번 겹치게 한다
		for (int round = 0; round < 10; round++) {
			TestUser user = signUp();

			List<ApiResponse> responses = Concurrently.run(bodies.size(),
					i -> ApiResponse.of(patch(user, bodies.get(i))));

			assertThat(responses).extracting(ApiResponse::status).containsOnly(200);
			JsonNode settings = settings(user);
			assertThat(settings.get("reviewEnabled").asBoolean()).isTrue();
			assertThat(settings.get("reviewTime").asString()).isEqualTo("06:30");
			assertThat(settings.get("timeZone").asString()).isEqualTo("Europe/London");
			assertThat(settings.get("hidePreview").asBoolean()).isTrue();
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-01 PATCH /me/settings를 로그인하지 않고 부르면 → 401 UNAUTHORIZED")
	void settingsRequireLogin() {
		expectLoginRequired(api(), c -> c.patch()
			.uri("/me/settings")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("reviewEnabled", true))
			.exchange());
	}

	private static RestTestClient.ResponseSpec patch(TestUser user, Map<String, Object> body) {
		return user.api().patch().uri("/me/settings").contentType(MediaType.APPLICATION_JSON).body(body).exchange();
	}

	private static JsonNode settings(TestUser user) {
		return expectJson(user.api().get().uri("/me").exchange(), 200).get("settings");
	}

}
