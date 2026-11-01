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
import java.util.UUID;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * CAP-01 찍은 사진은 저절로 저장된다. 앱은 썸네일이 사라진 뒤(저장 확정 뒤) {@code POST /sessions/{id}/photos}로 등록하고,
 * 서버는 201 + {@code photoId}, 업로드 주소(10분)를 준다(docs/dev/api/session-capture.md). 셔터·썸네일은 앱이 한다.
 * 같은 꼬리표로 다시 보내는 규칙은 {@link PCap03IdempotencyTest}, 50장 제한은 {@link PCap04PhotoLimitTest}가 본다.
 */
class Cap01RegisterPhotoTest extends AcceptanceTest {

	/** "최대 8MB"를 8 × 1024 × 1024 바이트로 옮겼다(검토표 해석 9) */
	private static final int EIGHT_MB = 8 * 1024 * 1024;

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 열린 세션에 사진을 등록하면 → 201, photoId는 ph_, uploadUrl, uploadHeaders의 Content-Type image/jpeg, expiresAt은 10분 뒤")
	void registerPhoto() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Instant now = clock().now();

		JsonNode photo = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);

		assertThat(photo.get("photoId").asString()).startsWith("ph_");
		assertThat(photo.get("uploadUrl").asString()).startsWith("http");
		assertThat(photo.get("uploadHeaders").get("Content-Type").asString()).isEqualTo("image/jpeg");
		assertThat(Instant.parse(photo.get("expiresAt").asString())).isEqualTo(now.plus(Duration.ofMinutes(10)));
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 사진을 2장 등록하면 → 서로 다른 photoId와 서로 다른 uploadUrl")
	void eachPhotoGetsItsOwnUpload() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));

		JsonNode first = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);
		JsonNode second = expectJson(Capture.register(user, sessionId, Capture.photo(2)), 201);

		assertThat(second.get("photoId").asString()).isNotEqualTo(first.get("photoId").asString());
		assertThat(second.get("uploadUrl").asString()).isNotEqualTo(first.get("uploadUrl").asString());
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 선택 항목(pageNumber, clientOcr) 없이도, 함께 보내도 → 둘 다 201")
	void optionalFieldsAreOptional() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> withOptional = Capture.photo(2);
		withOptional.put("pageNumber", 158);
		withOptional.put("clientOcr", Map.of("engine", "apple-vision", "engineVersion", "iOS 26.0", "lines",
				List.of(Map.of("text", "만든 예시 문장", "bbox", List.of(0.08, 0.21, 0.84, 0.03),
						"confidence", 0.94))));

		expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);
		expectJson(Capture.register(user, sessionId, withOptional), 201);

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(2);
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 byteSize가 딱 8MB(8388608)면 → 201")
	void exactlyEightMegabytesIsAccepted() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> body = Capture.photo(1);
		body.put("byteSize", EIGHT_MB);

		expectJson(Capture.register(user, sessionId, body), 201);
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 byteSize가 8MB보다 1바이트 크면 → 413 PHOTO_TOO_LARGE, 사진 수는 0 그대로")
	void overEightMegabytesIsRejected() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> body = Capture.photo(1);
		body.put("byteSize", EIGHT_MB + 1);

		expectError(Capture.register(user, sessionId, body), 413, "PHOTO_TOO_LARGE");

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 shotOrder가 없거나, contentType이 image/jpeg가 아니면(image/heic) → 각각 422 VALIDATION_FAILED, 사진 수 0")
	void invalidRegistrationIsRejected() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> noShotOrder = Capture.photo(1);
		noShotOrder.remove("shotOrder");
		Map<String, Object> heic = Capture.photo(1);
		heic.put("contentType", "image/heic");

		expectError(Capture.register(user, sessionId, noShotOrder), 422, "VALIDATION_FAILED");
		expectError(Capture.register(user, sessionId, heic), 422, "VALIDATION_FAILED");

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 Idempotency-Key 헤더 없이 등록하면 → 400 BAD_REQUEST, 사진 수 0")
	void idempotencyKeyIsRequired() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> body = Capture.photo(1);

		expectError(user.api()
			.post()
			.uri("/sessions/{sessionId}/photos", sessionId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange(), 400, "BAD_REQUEST");

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 없는 세션에 등록하면 → 404 NOT_FOUND")
	void unknownSession() {
		TestUser user = signUp();
		String unknown = "se_doesnotexist";

		expectError(Capture.register(user, unknown, Capture.photo(1)), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 다른 사용자의 세션에 등록하면 → 404 NOT_FOUND, 주인의 사진 수 0 그대로")
	void otherUsersSessionIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String sessionId = Sessions.start(owner, Books.add(owner, "책", null));
		Map<String, Object> body = Capture.photo(1);

		expectHiddenFromOtherUser(stranger, c -> c.post()
			.uri("/sessions/{sessionId}/photos", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString())
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange());

		assertThat(Sessions.get(owner, sessionId).get("photoCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-01 로그인하지 않고 등록하면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> body = Capture.photo(1);

		expectLoginRequired(api(), c -> c.post()
			.uri("/sessions/{sessionId}/photos", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString())
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange());
	}

}
