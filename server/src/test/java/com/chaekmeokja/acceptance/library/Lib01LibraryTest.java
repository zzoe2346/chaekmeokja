package com.chaekmeokja.acceptance.library;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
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
 * LIB-01 서재 홈. {@code GET /library}와 책 목록 {@code GET /books}(커서 페이지, docs/dev/api/library.md·conventions.md).
 * <p>
 * {@code GET /library}의 다른 기능 값 중 세션이 있어야 보이는 것(openSession, pending의 review, lastReadAt)은
 * {@link Sessions}로 만들어 여기서 확인하고, session-capture 구현 때 pending을 뗀다(검토표 "표시"). 남긴 문장이 있어야 보이는 것
 * (todayReview, recentHighlights, pending의 action)은 워커 결과가 필요해 그 기능의 인수 테스트가 본다(검토표 해석 9).
 */
class Lib01LibraryTest extends AcceptanceTest {

	private static final Duration STEP = Duration.ofSeconds(30);

	// ---- GET /library: library가 채우는 값 ----

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 책도 세션도 없는 새 사용자의 서재 → 200, 모든 키가 있고 openSession·todayReview null, 목록은 빈 배열, 개수는 0")
	void emptyLibraryShape() {
		TestUser user = signUp();

		JsonNode library = library(user);

		assertThat(library.has("openSession")).isTrue();
		assertThat(library.get("openSession").isNull()).isTrue();
		assertThat(library.get("pending").isArray()).isTrue();
		assertThat(library.get("pending").isEmpty()).isTrue();
		assertThat(library.get("pendingTotal").isNumber()).isTrue();
		assertThat(library.get("pendingTotal").asInt()).isZero();
		assertThat(library.get("finishedBookCount").isNumber()).isTrue();
		assertThat(library.get("finishedBookCount").asInt()).isZero();
		assertThat(library.get("readingBooks").isArray()).isTrue();
		assertThat(library.get("readingBooks").isEmpty()).isTrue();
		assertThat(library.has("todayReview")).isTrue();
		assertThat(library.get("todayReview").isNull()).isTrue();
		assertThat(library.get("recentHighlights").isArray()).isTrue();
		assertThat(library.get("recentHighlights").isEmpty()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 책 두 권을 추가하면 → readingBooks에 최근 추가한 순, 먼저 추가한 책은 제목·저자·문장 0개·lastReadAt null, 저자 없는 책은 author null")
	void readingBooksListAddedBooks() {
		TestUser user = signUp();
		String first = Books.add(user, "아주 작은 습관의 힘", "제임스 클리어");
		clock().advance(STEP);
		String second = Books.add(user, "저자 없는 책", null);

		JsonNode reading = library(user).get("readingBooks");

		assertThat(ids(reading)).containsExactly(second, first);
		JsonNode older = reading.get(1);
		assertThat(older.get("title").asString()).isEqualTo("아주 작은 습관의 힘");
		assertThat(older.get("author").asString()).isEqualTo("제임스 클리어");
		assertThat(older.get("highlightCount").isNumber()).isTrue();
		assertThat(older.get("highlightCount").asInt()).isZero();
		assertThat(older.has("lastReadAt")).isTrue();
		assertThat(older.get("lastReadAt").isNull()).isTrue();
		assertThat(reading.get(0).has("author")).isTrue();
		assertThat(reading.get(0).get("author").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 세 권 중 두 권을 다 읽음으로 바꾸면 → readingBooks에는 한 권, finishedBookCount 2")
	void finishedBooksAreCountedNotListed() {
		TestUser user = signUp();
		String reading = Books.add(user, "읽는 책", null);
		String done1 = Books.add(user, "다 읽은 책 1", null);
		String done2 = Books.add(user, "다 읽은 책 2", null);
		finish(user, done1);
		finish(user, done2);

		JsonNode library = library(user);

		assertThat(ids(library.get("readingBooks"))).containsExactly(reading);
		assertThat(library.get("finishedBookCount").asInt()).isEqualTo(2);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 다른 사용자가 책을 추가해도 → 내 서재와 책 목록은 비어 있다")
	void otherUsersBooksAreNotShown() {
		TestUser owner = signUp();
		TestUser me = signUp();
		String finished = Books.add(owner, "남의 책", null);
		Books.add(owner, "남의 다른 책", null);
		finish(owner, finished);

		JsonNode library = library(me);

		assertThat(library.get("readingBooks").isEmpty()).isTrue();
		assertThat(library.get("finishedBookCount").asInt()).isZero();
		JsonNode books = expectJson(me.api().get().uri("/books").exchange(), 200);
		assertThat(books.get("items").isEmpty()).isTrue();
		assertThat(books.get("nextCursor").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 로그인하지 않고 서재·책 목록을 부르면 → 401 UNAUTHORIZED")
	void loginRequired() {
		expectLoginRequired(api(), c -> c.get().uri("/library").exchange());
		expectLoginRequired(api(), c -> c.get().uri("/books").exchange());
	}

	// ---- GET /books: 상태 거르기 ----

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 status=reading·finished로 거르면 → 그 상태의 책만, status 없이 부르면 → 모든 책")
	void filterByStatus() {
		TestUser user = signUp();
		String a = Books.add(user, "읽는 책 A", null);
		clock().advance(STEP);
		String b = Books.add(user, "읽는 책 B", null);
		clock().advance(STEP);
		String done = Books.add(user, "다 읽은 책", null);
		finish(user, done);

		JsonNode reading = books(user, "/books?status=reading");
		JsonNode finished = books(user, "/books?status=finished");
		JsonNode all = books(user, "/books");

		assertThat(ids(reading.get("items"))).containsExactly(b, a);
		assertThat(ids(finished.get("items"))).containsExactly(done);
		assertThat(finished.get("items").get(0).get("status").asString()).isEqualTo("finished");
		assertThat(ids(all.get("items"))).containsExactlyInAnyOrder(a, b, done);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 status가 reading·finished가 아니면 → 422 VALIDATION_FAILED")
	void unknownStatusIsRejected() {
		TestUser user = signUp();
		String status = "done";

		expectError(user.api().get().uri("/books?status={status}", status).exchange(), 422, "VALIDATION_FAILED");
	}

	// ---- GET /books: 커서 페이지(conventions.md "페이지네이션") ----

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 책이 21권이고 limit 없이 부르면 → 첫 페이지 20권과 nextCursor, 다음 페이지 1권과 nextCursor null")
	void defaultLimitIsTwenty() {
		TestUser user = signUp();
		List<String> added = addBooks(user, 21);

		JsonNode first = books(user, "/books");
		assertThat(first.get("items").size()).isEqualTo(20);
		assertThat(first.get("nextCursor").isString()).isTrue();
		JsonNode second = page(user, first.get("nextCursor").asString(), null);

		assertThat(ids(second.get("items"))).containsExactly(added.get(0));
		assertThat(second.get("nextCursor").isNull()).isTrue();
		assertThat(ids(first.get("items"))).containsExactlyElementsOf(newestFirst(added).subList(0, 20));
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 책이 딱 20권이고 limit 없이 부르면 → 20권과 nextCursor null(빈 다음 페이지를 주지 않는다)")
	void exactlyOnePageHasNoCursor() {
		TestUser user = signUp();
		List<String> added = addBooks(user, 20);

		JsonNode first = books(user, "/books");

		assertThat(ids(first.get("items"))).containsExactlyElementsOf(newestFirst(added));
		assertThat(first.get("nextCursor").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 책이 51권이고 limit=50이면 → 첫 페이지 50권과 nextCursor, 다음 페이지 1권과 nextCursor null")
	void maxLimitIsFifty() {
		TestUser user = signUp();
		List<String> added = addBooks(user, 51);

		JsonNode first = page(user, null, 50);
		assertThat(first.get("items").size()).isEqualTo(50);
		assertThat(first.get("nextCursor").isString()).isTrue();
		JsonNode second = page(user, first.get("nextCursor").asString(), 50);

		assertThat(ids(second.get("items"))).containsExactly(added.get(0));
		assertThat(second.get("nextCursor").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 책이 2권이고 limit=1이면 → 최근 추가한 1권과 nextCursor, 다음 페이지 먼저 추가한 1권과 nextCursor null")
	void limitOfOneIsAccepted() {
		TestUser user = signUp();
		List<String> added = addBooks(user, 2);

		JsonNode first = page(user, null, 1);
		assertThat(ids(first.get("items"))).containsExactly(added.get(1));
		assertThat(first.get("nextCursor").isString()).isTrue();
		JsonNode second = page(user, first.get("nextCursor").asString(), 1);

		assertThat(ids(second.get("items"))).containsExactly(added.get(0));
		assertThat(second.get("nextCursor").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 limit이 51, 0, -1, 숫자가 아니면 → 각각 422 VALIDATION_FAILED")
	void limitOutOfRangeIsRejected() {
		TestUser user = signUp();
		Books.add(user, "책", null);

		for (String limit : List.of("51", "0", "-1", "many")) {
			expectError(user.api().get().uri("/books?limit={limit}", limit).exchange(), 422, "VALIDATION_FAILED");
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 서버가 준 적 없는 cursor로 부르면 → 400 BAD_REQUEST")
	void unknownCursorIsRejected() {
		TestUser user = signUp();
		Books.add(user, "책", null);

		expectError(user.api().get().uri("/books?cursor={cursor}", "not-a-cursor").exchange(), 400, "BAD_REQUEST");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 limit=5로 12권을 넘기는 중간에 새 책을 추가해도 → 처음 12권이 빠짐도 겹침도 없이 최근 추가한 순으로 나온다")
	void cursorPagesDoNotSkipOrRepeat() {
		TestUser user = signUp();
		List<String> added = addBooks(user, 12);

		List<String> seen = new ArrayList<>();
		JsonNode page = page(user, null, 5);
		seen.addAll(ids(page.get("items")));
		clock().advance(STEP);
		Books.add(user, "넘기는 중에 추가한 책", null);
		while (!page.get("nextCursor").isNull()) {
			page = page(user, page.get("nextCursor").asString(), 5);
			assertThat(page.get("items").size()).isLessThanOrEqualTo(5);
			seen.addAll(ids(page.get("items")));
		}

		assertThat(seen).containsExactlyElementsOf(newestFirst(added));
	}

	// ---- GET /library: session-capture 구현 때 pending을 뗀다 ----

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 독서를 시작하면 → openSession에 세션 id·bookId·startedAt·photoCount 0, 끝내면 → openSession null")
	void openSessionAppearsUntilEnded() {
		TestUser user = signUp();
		String bookId = Books.add(user, "읽는 책", null);
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, bookId);

		JsonNode open = library(user).get("openSession");
		assertThat(open.get("id").asString()).isEqualTo(sessionId);
		assertThat(open.get("bookId").asString()).isEqualTo(bookId);
		assertThat(Instant.parse(open.get("startedAt").asString())).isEqualTo(startedAt);
		assertThat(open.get("photoCount").asInt()).isZero();

		clock().advance(Duration.ofMinutes(20));
		Sessions.end(user, sessionId);

		assertThat(library(user).get("openSession").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 사진 2장을 찍고 독서를 끝내면 → pending에 type review, 세션·책 제목·사진 2장·남은 2장·끝난 시각, pendingTotal 1")
	void reviewingSessionIsPending() {
		TestUser user = signUp();
		String bookId = Books.add(user, "되짚어 볼 책", null);
		String sessionId = Sessions.start(user, bookId);
		Sessions.registerPhoto(user, sessionId, 1);
		Sessions.registerPhoto(user, sessionId, 2);
		clock().advance(Duration.ofMinutes(30));
		Instant endedAt = clock().now();
		Sessions.end(user, sessionId);

		JsonNode library = library(user);

		assertThat(library.get("pending").size()).isEqualTo(1);
		JsonNode item = library.get("pending").get(0);
		assertThat(item.get("type").asString()).isEqualTo("review");
		assertThat(item.get("sessionId").asString()).isEqualTo(sessionId);
		assertThat(item.get("bookTitle").asString()).isEqualTo("되짚어 볼 책");
		assertThat(item.get("photoCount").asInt()).isEqualTo(2);
		assertThat(item.get("remainingPhotoCount").asInt()).isEqualTo(2);
		assertThat(Instant.parse(item.get("endedAt").asString())).isEqualTo(endedAt);
		assertThat(library.get("pendingTotal").asInt()).isEqualTo(1);
		assertThat(library.get("openSession").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 되짚어 보기가 20개면 → pending 20개·pendingTotal 20, 21개가 되면 → 최근 끝난 20개만·pendingTotal 21")
	void pendingIsCappedAtTwenty() {
		TestUser user = signUp();
		String bookId = Books.add(user, "많이 읽은 책", null);
		List<String> sessions = new ArrayList<>();
		for (int i = 0; i < 20; i++) {
			sessions.add(reviewingSession(user, bookId));
		}

		JsonNode twenty = library(user);
		assertThat(sessionIds(twenty.get("pending"))).containsExactlyElementsOf(newestFirst(sessions));
		assertThat(twenty.get("pendingTotal").asInt()).isEqualTo(20);

		sessions.add(reviewingSession(user, bookId));
		JsonNode twentyOne = library(user);

		assertThat(sessionIds(twentyOne.get("pending"))).containsExactlyElementsOf(newestFirst(sessions).subList(0, 20));
		assertThat(twentyOne.get("pendingTotal").asInt()).isEqualTo(21);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 되짚어 보기를 끝내지 않고 30일이 지나도 → pending에 그대로 남고 pendingTotal 1(P-REV-07 기한 없음)")
	void pendingStaysWithoutDeadline() {
		TestUser user = signUp();
		String bookId = Books.add(user, "오래 둔 책", null);
		String sessionId = reviewingSession(user, bookId);
		clock().advance(Duration.ofDays(30));
		// 시계를 1시간 넘게 움직였으니 액세스 토큰이 만료됐다. 같은 사람으로 다시 로그인한다
		TestUser later = signUp(user.identity());

		JsonNode library = library(later);

		assertThat(sessionIds(library.get("pending"))).containsExactly(sessionId);
		assertThat(library.get("pendingTotal").asInt()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-01 먼저 추가한 책을 읽고 끝내면 → readingBooks·책 목록 맨 위로 오고 lastReadAt은 그 세션이 끝난 시각")
	void lastReadBookComesFirst() {
		TestUser user = signUp();
		String older = Books.add(user, "먼저 추가한 책", null);
		clock().advance(STEP);
		String newer = Books.add(user, "나중에 추가한 책", null);
		clock().advance(STEP);
		String sessionId = Sessions.start(user, older);
		clock().advance(Duration.ofMinutes(25));
		Instant endedAt = clock().now();
		Sessions.end(user, sessionId);

		JsonNode reading = library(user).get("readingBooks");
		JsonNode listed = books(user, "/books?status=reading");

		assertThat(ids(reading)).containsExactly(older, newer);
		assertThat(Instant.parse(reading.get(0).get("lastReadAt").asString())).isEqualTo(endedAt);
		assertThat(reading.get(1).get("lastReadAt").isNull()).isTrue();
		assertThat(ids(listed.get("items"))).containsExactly(older, newer);
	}

	private JsonNode library(TestUser user) {
		return expectJson(user.api().get().uri("/library").exchange(), 200);
	}

	private JsonNode books(TestUser user, String path) {
		return expectJson(user.api().get().uri(path).exchange(), 200);
	}

	/** {@code GET /books}에 cursor·limit을 붙여 부른다. null이면 붙이지 않는다 */
	private JsonNode page(TestUser user, String cursor, Integer limit) {
		if (cursor == null) {
			return expectJson(user.api().get().uri("/books?limit={limit}", limit).exchange(), 200);
		}
		if (limit == null) {
			return expectJson(user.api().get().uri("/books?cursor={cursor}", cursor).exchange(), 200);
		}
		return expectJson(user.api().get().uri("/books?cursor={cursor}&limit={limit}", cursor, limit).exchange(), 200);
	}

	/** 시각을 조금씩 움직이며 책을 n권 추가하고 추가한 순서대로 ID를 돌려준다(같은 시각이면 순서를 가릴 수 없다) */
	private List<String> addBooks(TestUser user, int count) {
		List<String> ids = new ArrayList<>();
		for (int i = 0; i < count; i++) {
			ids.add(Books.add(user, "책 " + i, null));
			clock().advance(Duration.ofSeconds(10));
		}
		return ids;
	}

	/** 사진 1장을 찍고 끝낸 세션(reviewing). 끝난 시각이 서로 다르게 시계를 움직인다 */
	private String reviewingSession(TestUser user, String bookId) {
		String sessionId = Sessions.start(user, bookId);
		Sessions.registerPhoto(user, sessionId, 1);
		clock().advance(Duration.ofMinutes(1));
		Sessions.end(user, sessionId);
		return sessionId;
	}

	private void finish(TestUser user, String bookId) {
		user.api()
			.patch()
			.uri("/books/{bookId}", bookId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("status", "finished"))
			.exchange()
			.expectStatus()
			.isOk();
	}

	private static List<String> ids(JsonNode items) {
		return items.valueStream().map(n -> n.get("id").asString()).toList();
	}

	private static List<String> sessionIds(JsonNode pending) {
		return pending.valueStream().map(n -> n.get("sessionId").asString()).toList();
	}

	private static List<String> newestFirst(List<String> addedInOrder) {
		return addedInOrder.reversed();
	}

}
