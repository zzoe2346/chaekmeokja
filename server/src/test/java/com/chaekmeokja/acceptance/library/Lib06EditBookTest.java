package com.chaekmeokja.acceptance.library;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashMap;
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
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * LIB-06 책 정보 고치기와 다시 읽는 중으로. {@code PATCH /books/{bookId}}는 보낸 칸만 바꾸고, 제목·저자를 바꿔 다른 책과
 * 같아지면 {@code 409 BOOK_DUPLICATE}(docs/dev/api/library.md). PATCH 성공은 200만 보고 바뀐 값은 상세로 확인한다(검토표 해석 5).
 */
class Lib06EditBookTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 제목과 저자를 고치면 → 200, 상세에 새 제목·저자, status는 reading 그대로")
	void editTitleAndAuthor() {
		TestUser user = signUp();
		String bookId = Books.add(user, "오타 난 제목", "오타 난 저자");

		patch(user, bookId, Map.of("title", "고친 제목", "author", "고친 저자")).expectStatus().isOk();

		JsonNode book = detail(user, bookId);
		assertThat(book.get("title").asString()).isEqualTo("고친 제목");
		assertThat(book.get("author").asString()).isEqualTo("고친 저자");
		assertThat(book.get("status").asString()).isEqualTo("reading");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 저자만 보내면 → 200, 저자만 바뀌고 제목은 그대로")
	void onlySentFieldsChange() {
		TestUser user = signUp();
		String bookId = Books.add(user, "그대로 둘 제목", "옛 저자");

		patch(user, bookId, Map.of("author", "새 저자")).expectStatus().isOk();

		JsonNode book = detail(user, bookId);
		assertThat(book.get("title").asString()).isEqualTo("그대로 둘 제목");
		assertThat(book.get("author").asString()).isEqualTo("새 저자");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 제목을 딱 1자로 고치면 → 200")
	void titleOfOneCharIsAccepted() {
		TestUser user = signUp();
		String bookId = Books.add(user, "긴 제목", null);

		patch(user, bookId, Map.of("title", "책")).expectStatus().isOk();

		assertThat(detail(user, bookId).get("title").asString()).isEqualTo("책");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 제목을 딱 100자로 고치면 → 200")
	void titleOfHundredCharsIsAccepted() {
		TestUser user = signUp();
		String bookId = Books.add(user, "짧은 제목", null);
		String title = "나".repeat(100);

		patch(user, bookId, Map.of("title", title)).expectStatus().isOk();

		assertThat(detail(user, bookId).get("title").asString()).isEqualTo(title);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 제목을 101자, 빈 문자열, 공백뿐, null로 고치면 → 각각 422 VALIDATION_FAILED, 제목은 그대로")
	void invalidTitleIsRejected() {
		TestUser user = signUp();
		String bookId = Books.add(user, "원래 제목", null);
		Map<String, Object> nullTitle = new HashMap<>();
		nullTitle.put("title", null);

		for (String title : List.of("나".repeat(101), "", "   ")) {
			expectError(patch(user, bookId, Map.of("title", title)), 422, "VALIDATION_FAILED");
		}
		expectError(patch(user, bookId, nullTitle), 422, "VALIDATION_FAILED");

		assertThat(detail(user, bookId).get("title").asString()).isEqualTo("원래 제목");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 다른 책과 같은 제목·저자로(공백·대소문자만 달라도) 고치면 → 409 BOOK_DUPLICATE, details.bookId는 그 다른 책, 내 책은 그대로")
	void editIntoDuplicateIsRejected() {
		TestUser user = signUp();
		String existing = Books.add(user, "Atomic Habits", "James Clear");
		String bookId = Books.add(user, "고칠 책", "다른 저자");
		Map<String, Object> sameAsExisting = Map.of("title", " atomic habits", "author", "JAMES CLEAR ");

		JsonNode error = expectError(patch(user, bookId, sameAsExisting), 409, "BOOK_DUPLICATE");

		assertThat(error.get("details").get("bookId").asString()).isEqualTo(existing);
		JsonNode book = detail(user, bookId);
		assertThat(book.get("title").asString()).isEqualTo("고칠 책");
		assertThat(book.get("author").asString()).isEqualTo("다른 저자");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 저자만 고쳐 다른 책과 같아지면 → 409 BOOK_DUPLICATE, details.bookId는 그 다른 책")
	void editAuthorIntoDuplicateIsRejected() {
		TestUser user = signUp();
		String existing = Books.add(user, "데미안", "헤르만 헤세");
		String bookId = Books.add(user, "데미안", "헤세");

		JsonNode error = expectError(patch(user, bookId, Map.of("author", "헤르만 헤세")), 409, "BOOK_DUPLICATE");

		assertThat(error.get("details").get("bookId").asString()).isEqualTo(existing);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 대소문자만 바꿔 자기 자신과 같은 제목으로 고치면 → 200(자기 자신은 중복이 아니다), 새 표기로 저장")
	void editCaseOfOwnTitle() {
		TestUser user = signUp();
		String bookId = Books.add(user, "atomic habits", "james clear");

		patch(user, bookId, Map.of("title", "Atomic Habits", "author", "James Clear")).expectStatus().isOk();

		JsonNode book = detail(user, bookId);
		assertThat(book.get("title").asString()).isEqualTo("Atomic Habits");
		assertThat(book.get("author").asString()).isEqualTo("James Clear");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 다 읽은 책을 status reading으로 되돌리면 → 200, 서재 readingBooks에 돌아오고 finishedBookCount 0")
	void finishedBookBackToReading() {
		TestUser user = signUp();
		String bookId = Books.add(user, "다시 읽을 책", null);
		patch(user, bookId, Map.of("status", "finished")).expectStatus().isOk();

		patch(user, bookId, Map.of("status", "reading")).expectStatus().isOk();

		assertThat(detail(user, bookId).get("status").asString()).isEqualTo("reading");
		JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
		assertThat(library.get("readingBooks").valueStream().map(b -> b.get("id").asString())).containsExactly(bookId);
		assertThat(library.get("finishedBookCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 status를 reading·finished가 아닌 값으로 보내면 → 422 VALIDATION_FAILED, 상태는 그대로")
	void unknownStatusIsRejected() {
		TestUser user = signUp();
		String bookId = Books.add(user, "책", null);
		Map<String, Object> body = Map.of("status", "done");

		expectError(patch(user, bookId, body), 422, "VALIDATION_FAILED");

		assertThat(detail(user, bookId).get("status").asString()).isEqualTo("reading");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 두 책을 같은 제목·저자로 고치는 요청이 동시에 오면 → 하나는 200, 하나는 409 BOOK_DUPLICATE, 두 책이 같아지지 않는다")
	void concurrentEditsCannotCreateDuplicate() {
		TestUser user = signUp();
		List<String> books = List.of(Books.add(user, "첫째 책", null), Books.add(user, "둘째 책", null));
		Map<String, Object> same = Map.of("title", "같아질 제목", "author", "같은 저자");

		List<ApiResponse> responses = Concurrently.run(2, i -> ApiResponse.of(patch(user, books.get(i), same)));

		assertThat(responses).extracting(ApiResponse::status).containsExactlyInAnyOrder(200, 409);
		ApiResponse rejected = responses.stream().filter(r -> r.status() == 409).findFirst().orElseThrow();
		assertThat(rejected.body().get("code").asString()).isEqualTo("BOOK_DUPLICATE");
		long renamed = books.stream()
			.map(id -> detail(user, id).get("title").asString())
			.filter("같아질 제목"::equals)
			.count();
		assertThat(renamed).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 다른 사용자의 책을 고치면 → 404 NOT_FOUND, 주인의 책 제목은 그대로")
	void otherUsersBookIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String bookId = Books.add(owner, "남의 책", null);
		Map<String, Object> body = Map.of("title", "몰래 고친 제목");

		expectHiddenFromOtherUser(stranger, c -> c.patch()
			.uri("/books/{bookId}", bookId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange());

		assertThat(detail(owner, bookId).get("title").asString()).isEqualTo("남의 책");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 로그인하지 않고 책을 고치면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser owner = signUp();
		String bookId = Books.add(owner, "책", null);
		Map<String, Object> body = Map.of("title", "새 제목");

		expectLoginRequired(api(), c -> c.patch()
			.uri("/books/{bookId}", bookId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange());
	}

	// ---- session-capture 구현 때 pending을 뗀다 ----

	@Tag("pending")
	@Test
	@DisplayName("LIB-06 다 읽은 책으로 독서를 시작하면 → 그 책은 저절로 reading이 되고 서재 readingBooks에 돌아온다")
	void startingSessionReopensFinishedBook() {
		TestUser user = signUp();
		String bookId = Books.add(user, "다시 펼친 책", null);
		patch(user, bookId, Map.of("status", "finished")).expectStatus().isOk();

		Sessions.start(user, bookId);

		assertThat(detail(user, bookId).get("status").asString()).isEqualTo("reading");
		JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
		assertThat(library.get("readingBooks").valueStream().map(b -> b.get("id").asString())).containsExactly(bookId);
		assertThat(library.get("finishedBookCount").asInt()).isZero();
	}

	private RestTestClient.ResponseSpec patch(TestUser user, String bookId, Map<String, Object> body) {
		return user.api()
			.patch()
			.uri("/books/{bookId}", bookId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange();
	}

	private JsonNode detail(TestUser user, String bookId) {
		return expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
	}

}
