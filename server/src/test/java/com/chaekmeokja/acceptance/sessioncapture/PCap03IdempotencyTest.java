package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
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
import tools.jackson.databind.JsonNode;

/**
 * P-CAP-03 업로드 재시도에도 같은 사진은 두 번 저장되지 않는다. 사진 등록은 {@code Idempotency-Key}(사진마다 앱이 만든 꼬리표)를
 * 받고, 같은 꼬리표가 다시 오면 같은 {@code photoId}와 새 업로드 주소를 준다. 꼬리표와 요청 지문은 사진이 있는 한 기억된다
 * (docs/dev/api/session-capture.md, ADR 0010 4·8). 처리 중에 같은 꼬리표가 또 오면 {@code 409 IDEMPOTENCY_IN_PROGRESS}
 * (ADR 0010 3). 장부 안쪽(언제 지우는지)은 보지 않고 HTTP로 보이는 결과만 본다(검토표 "코드까지 읽을 테스트").
 */
class PCap03IdempotencyTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-03 같은 꼬리표·같은 본문으로 다시 등록하면 → 201, 같은 photoId, photoCount 1")
	void sameKeyReturnsSamePhoto() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String key = Capture.newKey();
		JsonNode first = expectJson(Capture.register(user, sessionId, key, Capture.photo(1)), 201);

		JsonNode again = expectJson(Capture.register(user, sessionId, key, Capture.photo(1)), 201);

		assertThat(again.get("photoId").asString()).isEqualTo(first.get("photoId").asString());
		assertThat(again.get("uploadUrl").asString()).isNotBlank();
		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-03 오프라인에 3일 있던 사진을 같은 꼬리표로 다시 보내면(세션은 그새 끝남) → 201, 같은 photoId, expiresAt은 지금부터 10분, photoCount 1")
	void sameKeyDaysLaterReturnsSamePhotoWithFreshUrl() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String key = Capture.newKey();
		JsonNode first = expectJson(Capture.register(user, sessionId, key, Capture.photo(1)), 201);
		Sessions.end(user, sessionId);
		clock().advance(Duration.ofDays(3));
		Instant now = clock().now();
		TestUser later = signUp(user.identity());

		JsonNode again = expectJson(Capture.register(later, sessionId, key, Capture.photo(1)), 201);

		assertThat(again.get("photoId").asString()).isEqualTo(first.get("photoId").asString());
		assertThat(Instant.parse(again.get("expiresAt").asString())).isEqualTo(now.plus(Duration.ofMinutes(10)));
		assertThat(Sessions.get(later, sessionId).get("photoCount").asInt()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-03 같은 꼬리표에 다른 본문(shotOrder 2)이 오면 → 422 IDEMPOTENCY_KEY_REUSED, photoCount 1")
	void sameKeyWithDifferentBodyIsRejected() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String key = Capture.newKey();
		expectJson(Capture.register(user, sessionId, key, Capture.photo(1)), 201);
		Map<String, Object> different = Capture.photo(2);

		expectError(Capture.register(user, sessionId, key, different), 422, "IDEMPOTENCY_KEY_REUSED");

		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-03 같은 꼬리표로 등록 요청 5개가 동시에 오면 → 각각 201(모두 같은 photoId) 또는 409 IDEMPOTENCY_IN_PROGRESS, 201이 하나 이상, photoCount 1")
	void concurrentSameKeyStoresOnePhoto() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String key = Capture.newKey();

		List<ApiResponse> responses = Concurrently.run(5,
				i -> ApiResponse.of(Capture.register(user, sessionId, key, Capture.photo(1))));

		List<String> photoIds = responses.stream()
			.filter(r -> r.status() == 201)
			.map(r -> r.body().get("photoId").asString())
			.toList();
		assertThat(photoIds).isNotEmpty();
		assertThat(photoIds).containsOnly(photoIds.get(0));
		assertThat(responses.stream().filter(r -> r.status() != 201)).allSatisfy(r -> {
			assertThat(r.status()).isEqualTo(409);
			assertThat(r.body().get("code").asString()).isEqualTo("IDEMPOTENCY_IN_PROGRESS");
		});
		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-03 같은 꼬리표 동시 요청(409 IDEMPOTENCY_IN_PROGRESS가 섞일 수 있음)이 끝난 뒤 같은 꼬리표로 다시 보내면 → 201, 그 사진의 photoId")
	void retryAfterBurstGetsPhoto() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String key = Capture.newKey();
		List<ApiResponse> burst = Concurrently.run(5,
				i -> ApiResponse.of(Capture.register(user, sessionId, key, Capture.photo(1))));
		String photoId = burst.stream()
			.filter(r -> r.status() == 201)
			.map(r -> r.body().get("photoId").asString())
			.findFirst()
			.orElseThrow();

		JsonNode retried = expectJson(Capture.register(user, sessionId, key, Capture.photo(1)), 201);

		assertThat(retried.get("photoId").asString()).isEqualTo(photoId);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-CAP-03 다른 사용자가 같은 꼬리표를 쓰면 → 둘 다 201, 서로 다른 photoId(꼬리표는 사용자마다 따로)")
	void keysArePerUser() {
		TestUser first = signUp();
		TestUser second = signUp();
		String key = Capture.newKey();
		String firstSession = Sessions.start(first, Books.add(first, "책", null));
		String secondSession = Sessions.start(second, Books.add(second, "책", null));

		JsonNode a = expectJson(Capture.register(first, firstSession, key, Capture.photo(1)), 201);
		JsonNode b = expectJson(Capture.register(second, secondSession, key, Capture.photo(1)), 201);

		assertThat(b.get("photoId").asString()).isNotEqualTo(a.get("photoId").asString());
	}

}
