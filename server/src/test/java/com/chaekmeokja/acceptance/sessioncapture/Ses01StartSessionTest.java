package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;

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
 * SES-01 독서 시작. {@code POST /sessions}는 201 + 세션, 이미 열린 세션이 있으면 {@code 409 SESSION_ALREADY_OPEN}
 * (docs/dev/api/session-capture.md). 동시에 여러 번 부르는 경우는 {@link PSes01OneOpenSessionTest}가 본다.
 * 책 고르기 시트의 순서와 화면 이동은 앱이 한다(검토표 "앱 확인 대상").
 */
class Ses01StartSessionTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("SES-01 책을 골라 시작하면 → 201, id는 se_, bookId, status open, startedAt은 지금, endedAt·readSeconds null, photoCount 0")
	void startSession() {
		TestUser user = signUp();
		String bookId = Books.add(user, "읽을 책", null);
		Instant now = clock().now();

		JsonNode session = expectJson(Capture.start(user, bookId), 201);

		assertThat(session.get("id").asString()).startsWith("se_");
		assertThat(session.get("bookId").asString()).isEqualTo(bookId);
		assertThat(session.get("status").asString()).isEqualTo("open");
		assertThat(Instant.parse(session.get("startedAt").asString())).isEqualTo(now);
		assertThat(Instant.parse(session.get("lastActivityAt").asString())).isEqualTo(now);
		assertThat(session.has("endedAt")).isTrue();
		assertThat(session.get("endedAt").isNull()).isTrue();
		assertThat(session.has("readSeconds")).isTrue();
		assertThat(session.get("readSeconds").isNull()).isTrue();
		assertThat(session.get("photoCount").isNumber()).isTrue();
		assertThat(session.get("photoCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 시작한 세션을 GET으로 부르면 → 200, 시작 응답과 같은 id·bookId·status·startedAt")
	void getStartedSession() {
		TestUser user = signUp();
		String bookId = Books.add(user, "읽을 책", null);
		JsonNode started = expectJson(Capture.start(user, bookId), 201);

		JsonNode session = expectJson(Capture.get(user, started.get("id").asString()), 200);

		assertThat(session.get("id").asString()).isEqualTo(started.get("id").asString());
		assertThat(session.get("bookId").asString()).isEqualTo(bookId);
		assertThat(session.get("status").asString()).isEqualTo("open");
		assertThat(session.get("startedAt").asString()).isEqualTo(started.get("startedAt").asString());
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 열린 세션이 있는데 다른 책으로 또 시작하면 → 409 SESSION_ALREADY_OPEN, details에 열린 세션의 sessionId·bookId")
	void secondOpenSessionIsRejected() {
		TestUser user = signUp();
		String firstBook = Books.add(user, "읽는 중인 책", null);
		String otherBook = Books.add(user, "다른 책", null);
		String openSession = Sessions.start(user, firstBook);

		JsonNode error = expectError(Capture.start(user, otherBook), 409, "SESSION_ALREADY_OPEN");

		assertThat(error.get("details").get("sessionId").asString()).isEqualTo(openSession);
		assertThat(error.get("details").get("bookId").asString()).isEqualTo(firstBook);
		assertThat(Sessions.get(user, openSession).get("status").asString()).isEqualTo("open");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 같은 책으로 또 시작해도 → 409 SESSION_ALREADY_OPEN, details.sessionId는 열린 세션")
	void sameBookTwiceIsRejected() {
		TestUser user = signUp();
		String bookId = Books.add(user, "읽는 중인 책", null);
		String openSession = Sessions.start(user, bookId);

		JsonNode error = expectError(Capture.start(user, bookId), 409, "SESSION_ALREADY_OPEN");

		assertThat(error.get("details").get("sessionId").asString()).isEqualTo(openSession);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 사진 없이 끝낸 뒤 다시 시작하면 → 201, 새 세션 ID")
	void startAgainAfterEnd() {
		TestUser user = signUp();
		String bookId = Books.add(user, "또 읽을 책", null);
		String first = Sessions.start(user, bookId);
		clock().advance(Duration.ofMinutes(10));
		Sessions.end(user, first);

		JsonNode second = expectJson(Capture.start(user, bookId), 201);

		assertThat(second.get("id").asString()).isNotEqualTo(first);
		assertThat(second.get("status").asString()).isEqualTo("open");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 끝내지 않은 되짚어 보기(reviewing)가 있어도 → 새 세션 201, 이전 세션은 reviewing 그대로(REV-13)")
	void reviewingSessionDoesNotBlock() {
		TestUser user = signUp();
		String bookId = Books.add(user, "되짚을 책", null);
		String reviewing = Sessions.start(user, bookId);
		Sessions.registerPhoto(user, reviewing, 1);
		clock().advance(Duration.ofMinutes(10));
		Sessions.end(user, reviewing);

		JsonNode next = expectJson(Capture.start(user, Books.add(user, "다음 책", null)), 201);

		assertThat(next.get("status").asString()).isEqualTo("open");
		assertThat(Sessions.get(user, reviewing).get("status").asString()).isEqualTo("reviewing");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 다 읽은 책으로 시작하면 → 201, 그 책은 다시 status reading(LIB-06)")
	void finishedBookBecomesReading() {
		TestUser user = signUp();
		String bookId = Books.add(user, "다 읽은 책", null);
		Map<String, Object> finished = Map.of("status", "finished");
		user.api()
			.patch()
			.uri("/books/{bookId}", bookId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(finished)
			.exchange()
			.expectStatus()
			.isOk();

		expectJson(Capture.start(user, bookId), 201);

		JsonNode book = expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
		assertThat(book.get("status").asString()).isEqualTo("reading");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 bookId 없이 시작하면 → 422 VALIDATION_FAILED, 세션이 생기지 않아 다음 시작은 201")
	void bookIdIsRequired() {
		TestUser user = signUp();
		Map<String, Object> empty = Map.of();

		expectError(user.api()
			.post()
			.uri("/sessions")
			.contentType(MediaType.APPLICATION_JSON)
			.body(empty)
			.exchange(), 422, "VALIDATION_FAILED");

		expectJson(Capture.start(user, Books.add(user, "책", null)), 201);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 없는 책으로 시작하면 → 404 NOT_FOUND")
	void unknownBook() {
		TestUser user = signUp();
		String unknown = "bk_doesnotexist";

		expectError(Capture.start(user, unknown), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 다른 사용자의 책으로 시작하면 → 404 NOT_FOUND, 세션이 생기지 않는다")
	void otherUsersBookIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String ownersBook = Books.add(owner, "남의 책", null);

		expectError(Capture.start(stranger, ownersBook), 404, "NOT_FOUND");

		expectJson(Capture.start(stranger, Books.add(stranger, "내 책", null)), 201);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 다른 사용자의 세션을 GET하면 → 404 NOT_FOUND")
	void otherUsersSessionIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String sessionId = Sessions.start(owner, Books.add(owner, "책", null));

		expectHiddenFromOtherUser(stranger, c -> c.get().uri("/sessions/{sessionId}", sessionId).exchange());
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 없는 세션을 GET하면 → 404 NOT_FOUND")
	void unknownSession() {
		TestUser user = signUp();
		String unknown = "se_doesnotexist";

		expectError(Capture.get(user, unknown), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-01 로그인하지 않고 POST /sessions, GET /sessions/{id}를 부르면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser user = signUp();
		String bookId = Books.add(user, "책", null);
		String sessionId = Sessions.start(user, bookId);
		Map<String, Object> body = Map.of("bookId", bookId);

		expectLoginRequired(api(),
				c -> c.post().uri("/sessions").contentType(MediaType.APPLICATION_JSON).body(body).exchange());
		expectLoginRequired(api(), c -> c.get().uri("/sessions/{sessionId}", sessionId).exchange());
	}

}
