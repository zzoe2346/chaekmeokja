package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.stream.IntStream;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * P-CAP-04 세션당 사진은 최대 50장, 넘으면 {@code 409 PHOTO_LIMIT_REACHED}. 다시 찍기로 교체된 사진은 세지 않는다
 * (docs/dev/api/session-capture.md). 50은 정책 값이라 서버 설정에서 읽고 {@code GET /app-config}의
 * {@code policies.maxPhotosPerSession}으로도 내려간다. 테스트도 그 값을 읽어 쓰고, 문서 값 50과 같은지 함께 본다.
 */
class PCap04PhotoLimitTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-04 사진을 딱 50장 등록하면 → 50장째도 201, photoCount 50")
	void fiftiethPhotoIsAccepted() {
		int limit = maxPhotosPerSession();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		registerPhotos(user, sessionId, limit - 1);

		expectJson(Capture.register(user, sessionId, Capture.photo(limit)), 201);

		assertThat(limit).isEqualTo(50);
		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(limit);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-04 50장이 있는 세션에 51장째를 등록하면 → 409 PHOTO_LIMIT_REACHED, photoCount 50 그대로")
	void fiftyFirstPhotoIsRejected() {
		int limit = maxPhotosPerSession();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		registerPhotos(user, sessionId, limit);

		expectError(Capture.register(user, sessionId, Capture.photo(limit + 1)), 409, "PHOTO_LIMIT_REACHED");

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(limit);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-04 50장인 세션이 끝난 뒤 늦은 사진이 와도 → 409 PHOTO_LIMIT_REACHED(늦은 사진도 센다)")
	void latePhotoCountsTowardLimit() {
		int limit = maxPhotosPerSession();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		registerPhotos(user, sessionId, limit);
		clock().advance(Duration.ofMinutes(30));
		Sessions.end(user, sessionId);

		expectError(Capture.register(user, sessionId, Capture.photo(limit + 1)), 409, "PHOTO_LIMIT_REACHED");

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(limit);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-04 50장인 세션에서 1번 사진을 다시 찍어(replacesPhotoId) 등록하면 → 201(교체는 세지 않는다), photoCount 50")
	void replacementIsNotCounted() {
		int limit = maxPhotosPerSession();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		List<String> photoIds = registerPhotos(user, sessionId, limit);
		Map<String, Object> retake = Capture.photo(1);
		retake.put("replacesPhotoId", photoIds.get(0));

		expectJson(Capture.register(user, sessionId, retake), 201);

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(limit);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-04 48장인 세션에 서로 다른 사진 5장이 동시에 오면 → 201 둘, 409 PHOTO_LIMIT_REACHED 셋, photoCount 50")
	void concurrentRegistrationsStopAtLimit() {
		int limit = maxPhotosPerSession();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		registerPhotos(user, sessionId, limit - 2);

		List<ApiResponse> responses = Concurrently.run(5,
				i -> ApiResponse.of(Capture.register(user, sessionId, Capture.photo(limit - 1 + i))));

		assertThat(responses).extracting(ApiResponse::status).containsExactlyInAnyOrder(201, 201, 409, 409, 409);
		assertThat(responses.stream().filter(r -> r.status() == 409))
			.allSatisfy(r -> assertThat(r.body().get("code").asString()).isEqualTo("PHOTO_LIMIT_REACHED"));
		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(limit);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-04 50장 제한은 세션마다 → 50장인 세션을 끝내고 새로 시작하면 첫 사진 201")
	void limitIsPerSession() {
		int limit = maxPhotosPerSession();
		TestUser user = signUp();
		String bookId = Books.add(user, "책", null);
		String full = Sessions.start(user, bookId);
		registerPhotos(user, full, limit);
		clock().advance(Duration.ofMinutes(30));
		Sessions.end(user, full);
		String next = Sessions.start(user, bookId);

		expectJson(Capture.register(user, next, Capture.photo(1)), 201);

		assertThat(Sessions.get(user, next).get("photoCount").asInt()).isEqualTo(1);
	}

	private int maxPhotosPerSession() {
		JsonNode config = expectJson(api().get().uri("/app-config").exchange(), 200);
		return config.get("policies").get("maxPhotosPerSession").asInt();
	}

	/** 1번부터 {@code count}번까지 등록하고 photoId를 순서대로 돌려준다 */
	private static List<String> registerPhotos(TestUser user, String sessionId, int count) {
		return IntStream.rangeClosed(1, count)
			.mapToObj(shotOrder -> Sessions.registerPhoto(user, sessionId, shotOrder))
			.toList();
	}

}
