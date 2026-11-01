package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * SES-03 독서 끝. {@code POST /sessions/{id}/end}는 {@code { endedAt }}(앱 시각, 없으면 서버 시각)을 받아 사진이 있으면
 * {@code reviewing}, 없으면 {@code done}으로 바꾸고, 이미 끝난 세션에는 현재 상태를 그대로 준다(멱등). 응답은 200 + 세션
 * (검토표 해석 3). 끝낸 뒤 어느 화면으로 갈지는 앱이 status로 고른다.
 */
class Ses03EndSessionTest extends AcceptanceTest {

	private static final Map<String, Object> SERVER_TIME = Map.of();

	@Tag("pending")
	@Test
	@DisplayName("SES-03 사진 없이 25분 읽고 끝내면 → 200, status done, endedAt은 서버 시각, readSeconds 1500")
	void endWithoutPhotos() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(25));

		JsonNode ended = expectJson(Capture.end(user, sessionId, SERVER_TIME), 200);

		assertThat(ended.get("id").asString()).isEqualTo(sessionId);
		assertThat(ended.get("status").asString()).isEqualTo("done");
		assertThat(Instant.parse(ended.get("endedAt").asString())).isEqualTo(startedAt.plus(Duration.ofMinutes(25)));
		assertThat(ended.get("readSeconds").asLong()).isEqualTo(1500);
		JsonNode session = Sessions.get(user, sessionId);
		assertThat(session.get("status").asString()).isEqualTo("done");
		assertThat(session.get("readSeconds").asLong()).isEqualTo(1500);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 사진을 1장 등록하고 끝내면 → 200, status reviewing, photoCount 1")
	void endWithPhotoGoesToReview() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Sessions.registerPhoto(user, sessionId, 1);
		clock().advance(Duration.ofMinutes(10));

		JsonNode ended = expectJson(Capture.end(user, sessionId, SERVER_TIME), 200);

		assertThat(ended.get("status").asString()).isEqualTo("reviewing");
		assertThat(ended.get("photoCount").asInt()).isEqualTo(1);
		assertThat(Sessions.get(user, sessionId).get("status").asString()).isEqualTo("reviewing");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 앱이 endedAt을 보내면 → 그 시각으로 닫는다: 30분 뒤 요청에 20분 시각 → endedAt 20분, readSeconds 1200")
	void appEndedAtIsUsed() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(30));
		Instant appEndedAt = startedAt.plus(Duration.ofMinutes(20));

		JsonNode ended = expectJson(Capture.end(user, sessionId, Map.of("endedAt", appEndedAt.toString())), 200);

		assertThat(Instant.parse(ended.get("endedAt").asString())).isEqualTo(appEndedAt);
		assertThat(ended.get("readSeconds").asLong()).isEqualTo(1200);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 endedAt이 startedAt보다 앞이면 → 422 VALIDATION_FAILED, 세션은 open 그대로")
	void endedAtBeforeStartIsRejected() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(5));
		Map<String, Object> beforeStart = Map.of("endedAt", startedAt.minusSeconds(1).toString());

		expectError(Capture.end(user, sessionId, beforeStart), 422, "VALIDATION_FAILED");

		assertThat(Sessions.get(user, sessionId).get("status").asString()).isEqualTo("open");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 endedAt이 startedAt과 딱 같으면 → 200, readSeconds 0")
	void endedAtEqualToStartIsAccepted() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(5));

		JsonNode ended = expectJson(Capture.end(user, sessionId, Map.of("endedAt", startedAt.toString())), 200);

		assertThat(Instant.parse(ended.get("endedAt").asString())).isEqualTo(startedAt);
		assertThat(ended.get("readSeconds").asLong()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 이미 끝낸 세션을 10분 뒤 또 끝내면 → 200, 처음 끝낸 status·endedAt·readSeconds 그대로(멱등)")
	void endTwiceKeepsFirstEnd() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(15));
		JsonNode first = expectJson(Capture.end(user, sessionId, SERVER_TIME), 200);
		clock().advance(Duration.ofMinutes(10));

		JsonNode second = expectJson(Capture.end(user, sessionId, SERVER_TIME), 200);

		assertThat(second.get("status").asString()).isEqualTo(first.get("status").asString());
		assertThat(Instant.parse(second.get("endedAt").asString()))
			.isEqualTo(Instant.parse(first.get("endedAt").asString()));
		assertThat(second.get("readSeconds").asLong()).isEqualTo(900);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 서로 다른 endedAt(시작 + 10분 + i초)으로 끝내기 5개가 동시에 오면 → 모두 200, 모든 응답과 GET의 endedAt이 하나로 같다, 세션은 done")
	void concurrentEndsAgree() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(12));

		// 시계가 멈춰 있어 서버 시각으로는 모두 같은 값이 된다. 요청마다 다른 시각을 보내 하나만 이기는지 본다
		List<ApiResponse> responses = Concurrently.run(5, i -> ApiResponse.of(Capture.end(user, sessionId,
				Map.of("endedAt", startedAt.plus(Duration.ofMinutes(10)).plusSeconds(i).toString()))));

		assertThat(responses).extracting(ApiResponse::status).containsOnly(200);
		JsonNode session = Sessions.get(user, sessionId);
		String endedAt = session.get("endedAt").asString();
		assertThat(responses).extracting(r -> r.body().get("endedAt").asString()).hasSize(5).containsOnly(endedAt);
		assertThat(session.get("status").asString()).isEqualTo("done");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 다른 사용자의 세션을 끝내면 → 404 NOT_FOUND, 주인의 세션은 open 그대로")
	void otherUsersSessionIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String sessionId = Sessions.start(owner, Books.add(owner, "책", null));

		expectHiddenFromOtherUser(stranger, c -> c.post()
			.uri("/sessions/{sessionId}/end", sessionId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(SERVER_TIME)
			.exchange());

		assertThat(Sessions.get(owner, sessionId).get("status").asString()).isEqualTo("open");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 없는 세션을 끝내면 → 404 NOT_FOUND")
	void unknownSession() {
		TestUser user = signUp();
		String unknown = "se_doesnotexist";

		expectError(Capture.end(user, unknown, SERVER_TIME), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-03 로그인하지 않고 끝내면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));

		expectLoginRequired(api(), c -> c.post()
			.uri("/sessions/{sessionId}/end", sessionId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(SERVER_TIME)
			.exchange());
	}

}
