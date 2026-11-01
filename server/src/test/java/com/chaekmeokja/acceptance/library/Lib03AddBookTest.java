package com.chaekmeokja.acceptance.library;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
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
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * LIB-03 책 추가. {@code POST /books}(docs/dev/api/library.md): 제목 1~100자 필수, 저자 선택,
 * 앞뒤 공백·대소문자를 무시하고 같은 제목·저자면 {@code 409 BOOK_DUPLICATE} + {@code details.bookId}.
 */
class Lib03AddBookTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 제목과 저자로 책을 추가하면 → 201, bk_ ID·제목·저자·status reading, 상세로도 같은 값")
	void addBook() {
		TestUser user = signUp();

		JsonNode book = expectJson(Books.post(user, "아주 작은 습관의 힘", "제임스 클리어"), 201);

		String id = book.get("id").asString();
		assertThat(id).startsWith("bk_");
		assertThat(book.get("title").asString()).isEqualTo("아주 작은 습관의 힘");
		assertThat(book.get("author").asString()).isEqualTo("제임스 클리어");
		assertThat(book.get("status").asString()).isEqualTo("reading");
		JsonNode detail = expectJson(user.api().get().uri("/books/{bookId}", id).exchange(), 200);
		assertThat(detail.get("title").asString()).isEqualTo("아주 작은 습관의 힘");
		assertThat(detail.get("author").asString()).isEqualTo("제임스 클리어");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 저자 없이 제목만 보내면 → 201, author 키가 있고 값은 null")
	void authorIsOptional() {
		TestUser user = signUp();

		JsonNode book = expectJson(Books.post(user, "저자를 모르는 책", null), 201);

		assertThat(book.has("author")).isTrue();
		assertThat(book.get("author").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 제목이 딱 1자면 → 201")
	void titleOfOneCharIsAccepted() {
		TestUser user = signUp();

		JsonNode book = expectJson(Books.post(user, "책", null), 201);

		assertThat(book.get("title").asString()).isEqualTo("책");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 제목이 딱 100자(한글)면 → 201")
	void titleOfHundredCharsIsAccepted() {
		TestUser user = signUp();
		String title = "가".repeat(100);

		JsonNode book = expectJson(Books.post(user, title, null), 201);

		assertThat(book.get("title").asString()).isEqualTo(title);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 제목이 101자, 빈 문자열, 공백뿐, 없음이면 → 각각 422 VALIDATION_FAILED, 책은 생기지 않는다")
	void invalidTitleIsRejected() {
		TestUser user = signUp();
		Map<String, Object> noTitle = Map.of("author", "저자");

		for (String title : List.of("가".repeat(101), "", "   ")) {
			expectError(Books.post(user, title, null), 422, "VALIDATION_FAILED");
		}
		expectError(post(user, noTitle), 422, "VALIDATION_FAILED");

		JsonNode books = expectJson(user.api().get().uri("/books").exchange(), 200);
		assertThat(books.get("items").isEmpty()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 같은 제목·저자를 다시 추가하면 → 409 BOOK_DUPLICATE, details.bookId는 처음 책, 책은 한 권 그대로")
	void exactDuplicateIsRejected() {
		TestUser user = signUp();
		String first = Books.add(user, "아주 작은 습관의 힘", "제임스 클리어");

		JsonNode error = expectError(Books.post(user, "아주 작은 습관의 힘", "제임스 클리어"), 409, "BOOK_DUPLICATE");

		assertThat(error.get("details").get("bookId").asString()).isEqualTo(first);
		JsonNode books = expectJson(user.api().get().uri("/books").exchange(), 200);
		assertThat(books.get("items").size()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 앞뒤 공백과 대소문자만 다른 제목·저자면 → 409 BOOK_DUPLICATE, details.bookId는 처음 책")
	void duplicateIgnoresSpacesAndCase() {
		TestUser user = signUp();
		String first = Books.add(user, "Atomic Habits", "James Clear");

		JsonNode error = expectError(Books.post(user, "  atomic HABITS ", "JAMES clear  "), 409, "BOOK_DUPLICATE");

		assertThat(error.get("details").get("bookId").asString()).isEqualTo(first);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 저자 없는 같은 제목을 다시 추가하면(저자 칸 없음·빈 문자열) → 둘 다 409 BOOK_DUPLICATE")
	void duplicateWithoutAuthor() {
		TestUser user = signUp();
		String first = Books.add(user, "저자를 모르는 책", null);

		JsonNode omitted = expectError(Books.post(user, "저자를 모르는 책", null), 409, "BOOK_DUPLICATE");
		JsonNode blank = expectError(Books.post(user, "저자를 모르는 책", ""), 409, "BOOK_DUPLICATE");

		assertThat(omitted.get("details").get("bookId").asString()).isEqualTo(first);
		assertThat(blank.get("details").get("bookId").asString()).isEqualTo(first);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 제목이 같아도 저자가 다르거나 한쪽만 저자가 있으면 → 201 다른 책")
	void sameTitleDifferentAuthorIsAnotherBook() {
		TestUser user = signUp();
		String first = Books.add(user, "데미안", "헤르만 헤세");

		String otherAuthor = Books.add(user, "데미안", "다른 저자");
		String noAuthor = Books.add(user, "데미안", null);

		assertThat(List.of(otherAuthor, noAuthor)).doesNotContain(first).doesNotHaveDuplicates();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 다 읽은 책과 같은 제목·저자를 추가하면 → 409 BOOK_DUPLICATE, details.bookId는 그 다 읽은 책")
	void finishedBookIsAlsoDuplicate() {
		TestUser user = signUp();
		String finished = Books.add(user, "다 읽은 책", "저자");
		user.api()
			.patch()
			.uri("/books/{bookId}", finished)
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("status", "finished"))
			.exchange()
			.expectStatus()
			.isOk();

		JsonNode error = expectError(Books.post(user, "다 읽은 책", "저자"), 409, "BOOK_DUPLICATE");

		assertThat(error.get("details").get("bookId").asString()).isEqualTo(finished);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 다른 사용자가 이미 가진 제목·저자를 추가하면 → 201(중복은 내 서재 안에서만 본다)")
	void duplicateIsPerUser() {
		TestUser other = signUp();
		TestUser me = signUp();
		String theirs = Books.add(other, "같이 읽는 책", "저자");

		JsonNode mine = expectJson(Books.post(me, "같이 읽는 책", "저자"), 201);

		assertThat(mine.get("id").asString()).isNotEqualTo(theirs);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 같은 책 추가 5개가 동시에 오면 → 201은 하나, 나머지는 409 BOOK_DUPLICATE이고 details.bookId는 만들어진 책")
	void concurrentDuplicatesCreateOneBook() {
		TestUser user = signUp();

		List<ApiResponse> responses = Concurrently.run(5, i -> ApiResponse.of(Books.post(user, "동시에 추가한 책", "저자")));

		List<ApiResponse> created = responses.stream().filter(r -> r.status() == 201).toList();
		assertThat(created).hasSize(1);
		String bookId = created.get(0).body().get("id").asString();
		assertThat(responses).filteredOn(r -> r.status() != 201).hasSize(4).allSatisfy(r -> {
			assertThat(r.status()).isEqualTo(409);
			assertThat(r.body().get("code").asString()).isEqualTo("BOOK_DUPLICATE");
			assertThat(r.body().get("details").get("bookId").asString()).isEqualTo(bookId);
		});
		JsonNode books = expectJson(user.api().get().uri("/books").exchange(), 200);
		assertThat(books.get("items").size()).isEqualTo(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-03 로그인하지 않고 책을 추가하면 → 401 UNAUTHORIZED")
	void loginRequired() {
		Map<String, Object> body = Map.of("title", "책");

		expectLoginRequired(api(),
				c -> c.post().uri("/books").contentType(MediaType.APPLICATION_JSON).body(body).exchange());
	}

	private RestTestClient.ResponseSpec post(TestUser user, Map<String, Object> body) {
		return user.api().post().uri("/books").contentType(MediaType.APPLICATION_JSON).body(new HashMap<>(body)).exchange();
	}

}
