package com.chaekmeokja.acceptance.booklibrary;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * LIB-05 사용자는 책을 지운다, P-DATA-02(이번 몫: 책 행). {@code DELETE /books/{bookId}}.
 */
class Lib05DeleteBookTest extends AcceptanceTest {

    @Test
    @DisplayName("LIB-05 책을 지우면 → 204 본문 없음, 그 뒤 상세 404 NOT_FOUND, 목록과 /library에 없다")
    void deleteHidesEverywhere() {
        TestUser user = signUp();
        String kept = BookRequests.addId(user, "남길 책", null);
        String bookId = BookRequests.addId(user, "지울 책", "저자");

        BookRequests.delete(user, bookId)
                .expectStatus()
                .isNoContent()
                .expectBody()
                .isEmpty();

        expectError(BookRequests.get(user, bookId), 404, "NOT_FOUND");
        assertThat(ids(expectJson(BookRequests.list(user, ""), 200).get("items")))
                .containsExactly(kept);
        JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
        assertThat(ids(library.get("readingBooks"))).containsExactly(kept);
        assertThat(library.get("readingBookTotal").asInt()).isEqualTo(1);
    }

    @Test
    @DisplayName("LIB-05 다 읽은 책을 지우면 → finishedBookCount에서도 빠진다")
    void deleteFinishedBook() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "다 읽고 지울 책", null);
        BookRequests.finish(user, bookId);

        BookRequests.delete(user, bookId).expectStatus().isNoContent();

        assertThat(expectJson(user.api().get().uri("/library").exchange(), 200)
                        .get("finishedBookCount")
                        .asInt())
                .isZero();
        assertThat(expectJson(BookRequests.list(user, "status=finished"), 200).get("items"))
                .isEmpty();
    }

    @Test
    @DisplayName("LIB-05 지운 책과 같은 제목·저자로 다시 추가하면 → 201(중복 검사에서도 사라진다), 새 ID")
    void addAgainAfterDelete() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "다시 넣을 책", "저자");
        BookRequests.delete(user, bookId).expectStatus().isNoContent();

        JsonNode again = expectJson(BookRequests.add(user, "다시 넣을 책", "저자"), 201);

        assertThat(again.get("id").asString()).isNotEqualTo(bookId);
    }

    @Test
    @DisplayName("LIB-05 지운 책을 다시 지우거나 고치면 → 404 NOT_FOUND")
    void deleteTwice() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "두 번 지울 책", null);
        BookRequests.delete(user, bookId).expectStatus().isNoContent();

        expectError(BookRequests.delete(user, bookId), 404, "NOT_FOUND");
        expectError(BookRequests.patch(user, bookId, java.util.Map.of("status", "finished")), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("LIB-05 같은 책을 동시에 두 번 지우면 × 5회 → 한 번은 204, 한 번은 404 NOT_FOUND")
    void concurrentDeletes() {
        TestUser user = signUp();
        for (int round = 0; round < 5; round++) {
            String bookId = BookRequests.addId(user, "동시 삭제 " + round, null);

            List<ApiResponse> responses = Concurrently.run(2, i -> ApiResponse.of(BookRequests.delete(user, bookId)));

            assertThat(responses.stream().map(ApiResponse::status).toList())
                    .as("round %d", round)
                    .containsExactlyInAnyOrder(204, 404);
        }
    }

    @Test
    @DisplayName("LIB-05 다른 사용자의 책을 지우면 → 404 NOT_FOUND, 그 책은 그대로")
    void otherUsersBook() {
        TestUser owner = signUp();
        String bookId = BookRequests.addId(owner, "남의 책", "저자");
        JsonNode before = expectJson(BookRequests.get(owner, bookId), 200);

        expectHiddenFromOtherUser(
                signUp(), c -> c.delete().uri("/books/{bookId}", bookId).exchange());

        assertThat(expectJson(BookRequests.get(owner, bookId), 200)).isEqualTo(before);
    }

    @Test
    @DisplayName("LIB-05 없는 책 ID면 → 404 NOT_FOUND")
    void unknownBook() {
        expectError(BookRequests.delete(signUp(), "bk_00000000000000000000"), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("LIB-05 로그인하지 않으면 → 401 UNAUTHORIZED, 책은 그대로")
    void loginRequired() {
        TestUser owner = signUp();
        String bookId = BookRequests.addId(owner, "로그인 확인", null);

        expectLoginRequired(
                api(), c -> c.delete().uri("/books/{bookId}", bookId).exchange());

        expectJson(BookRequests.get(owner, bookId), 200);
    }

    private static List<String> ids(JsonNode books) {
        List<String> ids = new ArrayList<>();
        books.forEach(book -> ids.add(book.get("id").asString()));
        return ids;
    }
}
