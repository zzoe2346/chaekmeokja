package com.chaekmeokja.acceptance.library;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * LIB-04 책 상세. {@code GET /books/{bookId}}: 책 정보 + {@code sessions} + {@code highlightCount}, {@code actionCount}
 * (docs/dev/api/library.md). 이 책의 문장·해보기 목록({@code GET /highlights?bookId=}, {@code GET /actions?bookId=})과
 * 문장·해보기가 있는 개수는 highlights·action 인수 테스트가 본다(검토표 해석 9).
 */
class Lib04BookDetailTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("LIB-04 읽은 적 없는 책의 상세 → 200, 책 정보와 sessions 빈 배열, highlightCount 0, actionCount 0")
	void newBookDetail() {
		TestUser user = signUp();
		String bookId = Books.add(user, "아주 작은 습관의 힘", "제임스 클리어");

		JsonNode book = detail(user, bookId);

		assertThat(book.get("id").asString()).isEqualTo(bookId);
		assertThat(book.get("title").asString()).isEqualTo("아주 작은 습관의 힘");
		assertThat(book.get("author").asString()).isEqualTo("제임스 클리어");
		assertThat(book.get("status").asString()).isEqualTo("reading");
		assertThat(book.get("sessions").isArray()).isTrue();
		assertThat(book.get("sessions").isEmpty()).isTrue();
		assertThat(book.get("highlightCount").isNumber()).isTrue();
		assertThat(book.get("highlightCount").asInt()).isZero();
		assertThat(book.get("actionCount").isNumber()).isTrue();
		assertThat(book.get("actionCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-04 없는 책 ID로 부르면 → 404 NOT_FOUND")
	void unknownBookIsNotFound() {
		TestUser user = signUp();
		String unknown = "bk_doesnotexist";

		expectError(user.api().get().uri("/books/{bookId}", unknown).exchange(), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-04 다른 사용자의 책 상세 → 404 NOT_FOUND")
	void otherUsersBookIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String bookId = Books.add(owner, "남의 책", null);

		expectHiddenFromOtherUser(stranger, c -> c.get().uri("/books/{bookId}", bookId).exchange());
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-04 로그인하지 않고 책 상세를 부르면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser owner = signUp();
		String bookId = Books.add(owner, "책", null);

		expectLoginRequired(api(), c -> c.get().uri("/books/{bookId}", bookId).exchange());
	}

	// ---- session-capture 구현 때 pending을 뗀다 ----

	@Tag("pending")
	@Test
	@DisplayName("LIB-04 이 책으로 두 번 읽으면 → sessions에 최근 순으로 id·startedAt·readSeconds·highlightCount 0, 다른 책의 세션은 없다")
	void sessionsOfThisBook() {
		TestUser user = signUp();
		String bookId = Books.add(user, "두 번 읽은 책", null);
		String otherBookId = Books.add(user, "다른 책", null);
		Instant firstStart = clock().now();
		String first = Sessions.start(user, bookId);
		clock().advance(Duration.ofMinutes(15));
		Sessions.end(user, first);
		clock().advance(Duration.ofMinutes(2));
		Sessions.end(user, Sessions.start(user, otherBookId));
		clock().advance(Duration.ofMinutes(2));
		Instant secondStart = clock().now();
		String second = Sessions.start(user, bookId);
		clock().advance(Duration.ofMinutes(30));
		Sessions.end(user, second);

		JsonNode sessions = detail(user, bookId).get("sessions");

		assertThat(sessions.size()).isEqualTo(2);
		JsonNode latest = sessions.get(0);
		assertThat(latest.get("id").asString()).isEqualTo(second);
		assertThat(Instant.parse(latest.get("startedAt").asString())).isEqualTo(secondStart);
		assertThat(latest.get("readSeconds").asLong()).isEqualTo(Duration.ofMinutes(30).toSeconds());
		assertThat(latest.get("highlightCount").asInt()).isZero();
		JsonNode earlier = sessions.get(1);
		assertThat(earlier.get("id").asString()).isEqualTo(first);
		assertThat(Instant.parse(earlier.get("startedAt").asString())).isEqualTo(firstStart);
		assertThat(earlier.get("readSeconds").asLong()).isEqualTo(Duration.ofMinutes(15).toSeconds());
	}

	private JsonNode detail(TestUser user, String bookId) {
		return expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
	}

}
