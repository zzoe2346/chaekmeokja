package com.chaekmeokja.acceptance.library;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * LIB-05 다 읽음 표시와 책 삭제. {@code PATCH /books/{bookId}} {@code status: finished}, {@code DELETE /books/{bookId}}
 * (docs/dev/api/library.md, P-DATA-02). 삭제 확인 창은 앱 몫이다. 저장소의 사진 파일은 뒤에서 지워 HTTP로 볼 수 없고,
 * 문장·해보기가 함께 지워지는지는 그것을 만들 수 있는 review·action 인수 테스트가 본다(검토표 해석 9).
 */
class Lib05FinishOrDeleteBookTest extends AcceptanceTest {

	private static final Map<String, Object> FINISHED = Map.of("status", "finished");

	@Tag("pending")
	@Test
	@DisplayName("LIB-05 다 읽음으로 바꾸면 → 200, 상세 status finished, 서재 readingBooks에서 빠지고 finishedBookCount 1, finished 목록에 나온다")
	void finishMovesBookOutOfReading() {
		TestUser user = signUp();
		String bookId = Books.add(user, "다 읽은 책", null);
		String other = Books.add(user, "아직 읽는 책", null);

		patch(user, bookId, FINISHED).expectStatus().isOk();

		JsonNode detail = expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
		assertThat(detail.get("status").asString()).isEqualTo("finished");
		JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
		assertThat(library.get("readingBooks").valueStream().map(b -> b.get("id").asString())).containsExactly(other);
		assertThat(library.get("finishedBookCount").asInt()).isEqualTo(1);
		JsonNode finished = expectJson(user.api().get().uri("/books?status=finished").exchange(), 200);
		assertThat(finished.get("items").valueStream().map(b -> b.get("id").asString())).containsExactly(bookId);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-05 책을 지우면 → 204, 상세 404 NOT_FOUND, 책 목록·서재에서 빠지고, 같은 제목·저자로 다시 추가하면 201 새 책")
	void deleteRemovesBook() {
		TestUser user = signUp();
		String bookId = Books.add(user, "지울 책", "저자");

		delete(user, bookId).expectStatus().isNoContent();

		expectError(user.api().get().uri("/books/{bookId}", bookId).exchange(), 404, "NOT_FOUND");
		JsonNode books = expectJson(user.api().get().uri("/books").exchange(), 200);
		assertThat(books.get("items").isEmpty()).isTrue();
		JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
		assertThat(library.get("readingBooks").isEmpty()).isTrue();
		String again = Books.add(user, "지울 책", "저자");
		assertThat(again).isNotEqualTo(bookId);
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-05 다 읽은 책을 지우면 → 204, finishedBookCount 0")
	void deleteFinishedBook() {
		TestUser user = signUp();
		String bookId = Books.add(user, "다 읽고 지울 책", null);
		patch(user, bookId, FINISHED).expectStatus().isOk();

		delete(user, bookId).expectStatus().isNoContent();

		JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
		assertThat(library.get("finishedBookCount").asInt()).isZero();
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-05 이미 지운 책을 다시 지우거나 다 읽음으로 바꾸면 → 404 NOT_FOUND")
	void deletedBookIsNotFound() {
		TestUser user = signUp();
		String bookId = Books.add(user, "지운 책", null);
		delete(user, bookId).expectStatus().isNoContent();

		expectError(delete(user, bookId), 404, "NOT_FOUND");
		expectError(patch(user, bookId, FINISHED), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-05 다른 사용자의 책을 지우거나 다 읽음으로 바꾸면 → 404 NOT_FOUND, 주인의 책은 그대로 읽는 중")
	void otherUsersBookIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String bookId = Books.add(owner, "남의 책", null);

		expectHiddenFromOtherUser(stranger, c -> c.delete().uri("/books/{bookId}", bookId).exchange());
		expectHiddenFromOtherUser(stranger, c -> c.patch()
			.uri("/books/{bookId}", bookId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(FINISHED)
			.exchange());

		JsonNode detail = expectJson(owner.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
		assertThat(detail.get("status").asString()).isEqualTo("reading");
	}

	@Tag("pending")
	@Test
	@DisplayName("LIB-05 로그인하지 않고 책을 지우면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser owner = signUp();
		String bookId = Books.add(owner, "책", null);

		expectLoginRequired(api(), c -> c.delete().uri("/books/{bookId}", bookId).exchange());
	}

	// ---- session-capture 구현 때 pending을 뗀다 ----

	@Tag("pending")
	@Test
	@DisplayName("LIB-05 독서 중인 책을 지우면 → 409 BOOK_HAS_OPEN_SESSION, 책은 남고, 독서를 끝낸 뒤에는 → 204")
	void bookWithOpenSessionCannotBeDeleted() {
		TestUser user = signUp();
		String bookId = Books.add(user, "읽는 중인 책", null);
		String sessionId = Sessions.start(user, bookId);

		expectError(delete(user, bookId), 409, "BOOK_HAS_OPEN_SESSION");
		expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);

		Sessions.end(user, sessionId);
		delete(user, bookId).expectStatus().isNoContent();
	}

	@Tag("pending")
	@Test
	@DisplayName("P-DATA-02 사진을 찍은 세션이 있는 책을 지우면 → 그 세션과 사진도 404 NOT_FOUND, 서재 이어서 하기에서도 빠진다")
	void deleteRemovesSessionsAndPhotos() {
		TestUser user = signUp();
		String bookId = Books.add(user, "사진을 찍은 책", null);
		String sessionId = Sessions.start(user, bookId);
		String photoId = Sessions.registerPhoto(user, sessionId, 1);
		Sessions.end(user, sessionId);
		Map<String, Object> page = Map.of("pageNumber", 12);

		delete(user, bookId).expectStatus().isNoContent();

		expectError(user.api().get().uri("/sessions/{sessionId}", sessionId).exchange(), 404, "NOT_FOUND");
		expectError(user.api()
			.patch()
			.uri("/photos/{photoId}", photoId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(page)
			.exchange(), 404, "NOT_FOUND");
		JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
		assertThat(library.get("pending").isEmpty()).isTrue();
		assertThat(library.get("pendingTotal").asInt()).isZero();
	}

	private RestTestClient.ResponseSpec patch(TestUser user, String bookId, Map<String, Object> body) {
		return user.api()
			.patch()
			.uri("/books/{bookId}", bookId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange();
	}

	private RestTestClient.ResponseSpec delete(TestUser user, String bookId) {
		return user.api().delete().uri("/books/{bookId}", bookId).exchange();
	}

}
