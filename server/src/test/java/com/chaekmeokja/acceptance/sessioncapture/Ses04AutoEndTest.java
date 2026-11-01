package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;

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
 * SES-04·P-SES-02 끝내기를 잊은 세션은 시작 후 6시간에 서버가 닫는다. {@code endedAt = startedAt + 6시간}, 읽은 시간은 6시간,
 * 활동 시각은 따지지 않는다(docs/dev/api/session-capture.md).
 * <p>
 * 자동 종료는 요청 없이 서버 스케줄러가 하므로 API로 바로 만들 수 없다. 서버 시계({@code clock()})를 움직이고, 스케줄러가
 * 돌 때까지 {@link Eventually}로 다시 불러 본다(지원 코드, 스케줄러 주기는 인수 테스트에서 0.2초). 시계를 1시간 넘게
 * 움직이면 액세스 토큰이 만료되므로 같은 사람으로 다시 로그인한다.
 */
class Ses04AutoEndTest extends AcceptanceTest {

	private static final Duration AUTO_END = Duration.ofHours(6);

	private static final long SIX_HOURS_IN_SECONDS = 21600;

	@Tag("pending")
	@Test
	@DisplayName("P-SES-02 시작 후 5시간 59분 59초 → 스케줄러가 돌아도 status open 그대로")
	void staysOpenJustBeforeSixHours() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(AUTO_END.minusSeconds(1));
		TestUser later = signUp(user.identity());

		Eventually.expectStill(() -> Sessions.get(later, sessionId), session -> {
			assertThat(session.get("status").asString()).isEqualTo("open");
			assertThat(session.get("endedAt").isNull()).isTrue();
		});
	}

	@Tag("pending")
	@Test
	@DisplayName("P-SES-02 사진 없는 세션이 시작 후 딱 6시간 → status done, endedAt은 시작 + 6시간, readSeconds 21600")
	void closesAtExactlySixHours() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(AUTO_END);
		TestUser later = signUp(user.identity());

		JsonNode session = Eventually.expect(() -> Sessions.get(later, sessionId),
				s -> assertThat(s.get("status").asString()).isEqualTo("done"));

		assertThat(Instant.parse(session.get("endedAt").asString())).isEqualTo(startedAt.plus(AUTO_END));
		assertThat(session.get("readSeconds").asLong()).isEqualTo(SIX_HOURS_IN_SECONDS);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-04 사진 있는 세션을 잊고 8시간 지나면 → status reviewing, endedAt은 시작 + 6시간(8시간이 아니다), readSeconds 21600")
	void forgottenSessionWithPhotosGoesToReview() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Sessions.registerPhoto(user, sessionId, 1);
		clock().advance(Duration.ofHours(8));
		TestUser later = signUp(user.identity());

		JsonNode session = Eventually.expect(() -> Sessions.get(later, sessionId),
				s -> assertThat(s.get("status").asString()).isEqualTo("reviewing"));

		assertThat(Instant.parse(session.get("endedAt").asString())).isEqualTo(startedAt.plus(AUTO_END));
		assertThat(session.get("readSeconds").asLong()).isEqualTo(SIX_HOURS_IN_SECONDS);
		assertThat(session.get("photoCount").asInt()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-04 업로드로 활동이 있어도(5시간 59분에 업로드 완료) → 시작 후 6시간에 닫힌다, endedAt은 시작 + 6시간")
	void activityDoesNotExtend() {
		Instant startedAt = PhotoStorage.useStorageTime();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		JsonNode registration = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);
		assertThat(PhotoStorage.upload(registration, PhotoStorage.fakeJpeg(Capture.BYTE_SIZE))).isEqualTo(200);
		clock().advance(AUTO_END.minusMinutes(1));
		TestUser later = signUp(user.identity());
		expectJson(Capture.uploaded(later, registration.get("photoId").asString()), 202);

		clock().advance(Duration.ofMinutes(1));

		JsonNode session = Eventually.expect(() -> Sessions.get(later, sessionId),
				s -> assertThat(s.get("status").asString()).isEqualTo("reviewing"));
		assertThat(Instant.parse(session.get("endedAt").asString())).isEqualTo(startedAt.plus(AUTO_END));
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-04 자동으로 닫힌 뒤 앱을 열면 → 새 세션 201, 닫힌 세션은 reviewing 그대로(되짚어 보기를 이어 갈 수 있다)")
	void canStartAgainAfterAutoEnd() {
		TestUser user = signUp();
		String bookId = Books.add(user, "책", null);
		String sessionId = Sessions.start(user, bookId);
		Sessions.registerPhoto(user, sessionId, 1);
		clock().advance(Duration.ofHours(7));
		TestUser later = signUp(user.identity());
		Eventually.expect(() -> Sessions.get(later, sessionId),
				s -> assertThat(s.get("status").asString()).isEqualTo("reviewing"));

		JsonNode next = expectJson(Capture.start(later, bookId), 201);

		assertThat(next.get("id").asString()).isNotEqualTo(sessionId);
		assertThat(Sessions.get(later, sessionId).get("status").asString()).isEqualTo("reviewing");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-04 사진 있는 세션이 자동으로 닫히면 → GET /library의 pending에 그 세션(되짚어 보기를 이어 갈 수 있다), openSession null")
	void autoEndedSessionIsPendingInLibrary() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Sessions.registerPhoto(user, sessionId, 1);
		clock().advance(Duration.ofHours(7));
		TestUser later = signUp(user.identity());

		JsonNode library = Eventually.expect(
				() -> expectJson(later.api().get().uri("/library").exchange(), 200),
				l -> assertThat(l.get("pending").valueStream().map(p -> p.get("sessionId").asString()))
					.containsExactly(sessionId));

		assertThat(library.get("openSession").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-04 자동으로 닫힌 세션에 끝내기를 부르면 → 200, status done·endedAt 시작 + 6시간 그대로(멱등)")
	void endAfterAutoEndKeepsAutoEnd() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofHours(7));
		TestUser later = signUp(user.identity());
		Eventually.expect(() -> Sessions.get(later, sessionId),
				s -> assertThat(s.get("status").asString()).isEqualTo("done"));

		JsonNode ended = expectJson(Capture.end(later, sessionId, Map.of()), 200);

		assertThat(ended.get("status").asString()).isEqualTo("done");
		assertThat(Instant.parse(ended.get("endedAt").asString())).isEqualTo(startedAt.plus(AUTO_END));
		assertThat(ended.get("readSeconds").asLong()).isEqualTo(SIX_HOURS_IN_SECONDS);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-SES-02 6시간이 지나 스케줄러보다 끝내기가 먼저 와도 → 200, endedAt은 시작 + 6시간, readSeconds 21600(최대 6시간으로 끊긴다)")
	void lateEndIsCappedAtSixHours() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofHours(7));
		TestUser later = signUp(user.identity());

		JsonNode ended = expectJson(Capture.end(later, sessionId, Map.of()), 200);

		assertThat(Instant.parse(ended.get("endedAt").asString())).isEqualTo(startedAt.plus(AUTO_END));
		assertThat(ended.get("readSeconds").asLong()).isEqualTo(SIX_HOURS_IN_SECONDS);
	}

	@Tag("pending")
	@Test
	@DisplayName("P-SES-02 6시간이 지난 열린 세션이 있어도 스케줄러보다 새 시작이 먼저 오면 → 201(지난 세션은 막지 않는다), 지난 세션은 done")
	void expiredSessionDoesNotBlockStart() {
		TestUser user = signUp();
		String bookId = Books.add(user, "책", null);
		String expired = Sessions.start(user, bookId);
		clock().advance(Duration.ofHours(7));
		TestUser later = signUp(user.identity());

		expectJson(Capture.start(later, bookId), 201);

		assertThat(Sessions.get(later, expired).get("status").asString()).isEqualTo("done");
	}

}
