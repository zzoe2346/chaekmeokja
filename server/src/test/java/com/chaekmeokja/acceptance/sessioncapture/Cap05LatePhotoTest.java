package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Eventually;
import com.chaekmeokja.acceptance.support.PhotoStorage;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * CAP-05 네트워크가 끊겨도 사진을 잃지 않는다. 오프라인에 쌓였던 사진은 세션이 끝난 뒤(자동 종료 포함)에 와도 그 세션의 사진으로
 * 받는다: {@code reviewing}은 그대로 받고, 사진 0장으로 {@code done}이 된 세션은 받고 {@code reviewing}으로 되돌린다
 * (docs/dev/api/session-capture.md "끝난 세션에 늦게 온 사진"). 같은 사진이 두 번 저장되지 않는 것은 {@link PCap03IdempotencyTest}.
 * <p>
 * 되짚어 보기를 마친 세션의 {@code 409 SESSION_CLOSED}는 마치기 전에 사진 분석이 끝나야 해서(워커 결과) 여기서 보지 않는다
 * (검토표 해석 12). 기기에 남겨 다시 올리기와 마치기·로그아웃 기다리기는 앱이 한다.
 */
class Cap05LatePhotoTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("CAP-05 reviewing 세션에 replacesPhotoId 없이 늦은 사진이 오면 → 201, status reviewing 그대로, photoCount 2")
	void latePhotoJoinsReviewingSession() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Sessions.registerPhoto(user, sessionId, 1);
		clock().advance(Duration.ofMinutes(20));
		Sessions.end(user, sessionId);
		clock().advance(Duration.ofMinutes(5));

		expectJson(Capture.register(user, sessionId, Capture.photo(2)), 201);

		JsonNode session = Sessions.get(user, sessionId);
		assertThat(session.get("status").asString()).isEqualTo("reviewing");
		assertThat(session.get("photoCount").asInt()).isEqualTo(2);
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-05 사진 0장으로 끝내 done인 세션에 늦은 사진이 오면 → 201, status reviewing으로 돌아가고 endedAt·readSeconds는 그대로")
	void latePhotoReopensReviewForDoneSession() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(30));
		JsonNode ended = Sessions.end(user, sessionId);
		assertThat(ended.get("status").asString()).isEqualTo("done");
		clock().advance(Duration.ofMinutes(10));

		expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);

		JsonNode session = Sessions.get(user, sessionId);
		assertThat(session.get("status").asString()).isEqualTo("reviewing");
		assertThat(session.get("photoCount").asInt()).isEqualTo(1);
		assertThat(session.get("endedAt").asString()).isEqualTo(ended.get("endedAt").asString());
		assertThat(session.get("readSeconds").asLong()).isEqualTo(1800);
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-05 사진 0장으로 자동 종료(done)된 세션에 하루 뒤 사진이 오면 → 201, status reviewing, endedAt은 시작 + 6시간 그대로")
	void latePhotoReopensReviewForAutoEndedSession() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofHours(6));
		TestUser later = signUp(user.identity());
		Eventually.expect(() -> Sessions.get(later, sessionId),
				s -> assertThat(s.get("status").asString()).isEqualTo("done"));
		clock().advance(Duration.ofDays(1));
		TestUser nextDay = signUp(user.identity());

		expectJson(Capture.register(nextDay, sessionId, Capture.photo(1)), 201);

		JsonNode session = Sessions.get(nextDay, sessionId);
		assertThat(session.get("status").asString()).isEqualTo("reviewing");
		assertThat(Instant.parse(session.get("endedAt").asString())).isEqualTo(startedAt.plus(Duration.ofHours(6)));
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-05 끝난 세션에 늦게 등록한 사진도 → 저장소에 올리고 업로드 완료를 알리면 202 queued")
	void latePhotoCanBeUploaded() {
		PhotoStorage.useStorageTime();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Sessions.registerPhoto(user, sessionId, 1);
		Sessions.end(user, sessionId);
		JsonNode registration = expectJson(Capture.register(user, sessionId, Capture.photo(2)), 201);
		assertThat(PhotoStorage.upload(registration, PhotoStorage.fakeJpeg(Capture.BYTE_SIZE))).isEqualTo(200);

		JsonNode queued = expectJson(Capture.uploaded(user, registration.get("photoId").asString()), 202);

		assertThat(queued.get("status").asString()).isEqualTo("queued");
	}

}
