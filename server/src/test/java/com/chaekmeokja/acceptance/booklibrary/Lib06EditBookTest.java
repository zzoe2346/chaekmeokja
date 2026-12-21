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
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * LIB-06 사용자는 책 정보를 고치고 다시 읽는 중으로 되돌린다, LIB-05 다 읽음으로 표시한다. {@code PATCH /books/{bookId}}.
 */
class Lib06EditBookTest extends AcceptanceTest {

    @Test
    @DisplayName("LIB-06 제목만 보내면 → 200, 본문이 GET /books/{id}와 같고 저자·상태는 그대로")
    void titleOnly() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "옛 제목", "저자");

        JsonNode patched = expectJson(BookRequests.patch(user, bookId, Map.of("title", "  새 제목 ")), 200);

        assertThat(patched.get("title").asString()).isEqualTo("새 제목");
        assertThat(patched.get("author").asString()).isEqualTo("저자");
        assertThat(patched.get("status").asString()).isEqualTo("reading");
        assertThat(patched).isEqualTo(expectJson(BookRequests.get(user, bookId), 200));
    }

    @Test
    @DisplayName("LIB-06 저자만 보내면 → 200, 제목·상태는 그대로")
    void authorOnly() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "그대로 제목", "옛 저자");

        JsonNode patched = expectJson(BookRequests.patch(user, bookId, Map.of("author", "새 저자")), 200);

        assertThat(patched.get("title").asString()).isEqualTo("그대로 제목");
        assertThat(patched.get("author").asString()).isEqualTo("새 저자");
        assertThat(patched.get("status").asString()).isEqualTo("reading");
        assertThat(patched).isEqualTo(expectJson(BookRequests.get(user, bookId), 200));
    }

    @Test
    @DisplayName("LIB-06 빈 본문 {}이면 → 200, 아무것도 바뀌지 않는다")
    void emptyBody() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "빈 본문", "저자");
        JsonNode before = expectJson(BookRequests.get(user, bookId), 200);

        JsonNode patched = expectJson(BookRequests.patch(user, bookId, Map.of()), 200);

        assertThat(patched).isEqualTo(before);
    }

    @Test
    @DisplayName("LIB-05 finished로 바꾸면 → /library의 readingBooks에서 빠지고 finishedBookCount +1, reading으로 되돌리면 → 돌아온다")
    void finishAndResume() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "다 읽을 책", null);

        JsonNode finished = expectJson(BookRequests.patch(user, bookId, Map.of("status", "finished")), 200);

        assertThat(finished.get("status").asString()).isEqualTo("finished");
        JsonNode afterFinish = library(user);
        assertThat(afterFinish.get("readingBooks")).isEmpty();
        assertThat(afterFinish.get("readingBookTotal").asInt()).isZero();
        assertThat(afterFinish.get("finishedBookCount").asInt()).isEqualTo(1);

        JsonNode resumed = expectJson(BookRequests.patch(user, bookId, Map.of("status", "reading")), 200);

        assertThat(resumed.get("status").asString()).isEqualTo("reading");
        JsonNode afterResume = library(user);
        assertThat(afterResume.get("readingBooks").get(0).get("id").asString()).isEqualTo(bookId);
        assertThat(afterResume.get("finishedBookCount").asInt()).isZero();
    }

    @Test
    @DisplayName("LIB-05 지금과 같은 상태를 다시 보내면 → 200")
    void sameStatusAgain() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "두 번 누르기", null);

        expectJson(BookRequests.patch(user, bookId, Map.of("status", "finished")), 200);
        JsonNode again = expectJson(BookRequests.patch(user, bookId, Map.of("status", "finished")), 200);
        JsonNode reading = expectJson(
                BookRequests.patch(user, BookRequests.addId(user, "읽는 중 다시", null), Map.of("status", "reading")), 200);

        assertThat(again.get("status").asString()).isEqualTo("finished");
        assertThat(reading.get("status").asString()).isEqualTo("reading");
    }

    @Test
    @DisplayName("LIB-06 title null이면 → 422 VALIDATION_FAILED, 책은 그대로")
    void titleNull() {
        Map<String, Object> body = new HashMap<>();
        body.put("title", null);
        expectUnchanged(body, 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-06 title이 101자이거나 공백만이면 → 422 VALIDATION_FAILED, 책은 그대로")
    void titleInvalid() {
        expectUnchanged(Map.of("title", "가".repeat(101)), 422, "VALIDATION_FAILED");
        expectUnchanged(Map.of("title", "   "), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-06 author가 101자면 → 422 VALIDATION_FAILED, 책은 그대로")
    void authorTooLong() {
        expectUnchanged(Map.of("author", "가".repeat(101)), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-05 status가 done이면 → 422 VALIDATION_FAILED, 책은 그대로")
    void unknownStatus() {
        expectUnchanged(Map.of("status", "done"), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-06 한 칸이 틀리면(제목은 맞고 status done) → 422 VALIDATION_FAILED, 맞은 칸도 바뀌지 않는다")
    void oneInvalidFieldChangesNothing() {
        expectUnchanged(Map.of("title", "바뀌면 안 되는 제목", "status", "done"), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-06 author null이나 빈 문자열이면 → 200, 저자가 지워진다(author null)")
    void clearAuthor() {
        TestUser user = signUp();
        String first = BookRequests.addId(user, "저자 지울 책 1", "저자");
        String second = BookRequests.addId(user, "저자 지울 책 2", "저자");
        Map<String, Object> nullAuthor = new HashMap<>();
        nullAuthor.put("author", null);

        JsonNode byNull = expectJson(BookRequests.patch(user, first, nullAuthor), 200);
        JsonNode byEmpty = expectJson(BookRequests.patch(user, second, Map.of("author", "")), 200);

        assertThat(byNull.get("author").isNull()).isTrue();
        assertThat(byEmpty.get("author").isNull()).isTrue();
        assertThat(expectJson(BookRequests.get(user, first), 200).get("author").isNull())
                .isTrue();
    }

    @Test
    @DisplayName("LIB-06 바꾼 제목이 다른 책과 같아지면(대소문자만 다름) → 409 BOOK_DUPLICATE와 그 책 ID, 책은 그대로")
    void becomesDuplicate() {
        TestUser user = signUp();
        String other = BookRequests.addId(user, "Existing", "저자");
        String bookId = BookRequests.addId(user, "바꿀 책", "저자");
        JsonNode before = expectJson(BookRequests.get(user, bookId), 200);

        JsonNode error = expectError(
                BookRequests.patch(user, bookId, Map.of("title", "existing", "status", "finished")),
                409,
                "BOOK_DUPLICATE");

        assertThat(error.get("details").get("bookId").asString()).isEqualTo(other);
        assertThat(expectJson(BookRequests.get(user, bookId), 200)).isEqualTo(before);
    }

    @Test
    @DisplayName("LIB-06 저자를 지워 저자 없는 같은 책과 같아지면 → 409 BOOK_DUPLICATE")
    void clearingAuthorBecomesDuplicate() {
        TestUser user = signUp();
        String other = BookRequests.addId(user, "같은 제목", null);
        String bookId = BookRequests.addId(user, "같은 제목", "저자");

        JsonNode error = expectError(BookRequests.patch(user, bookId, Map.of("author", "")), 409, "BOOK_DUPLICATE");

        assertThat(error.get("details").get("bookId").asString()).isEqualTo(other);
    }

    @Test
    @DisplayName("LIB-06 자기 제목의 대소문자만 바꾸면 → 200(자기 자신과는 겹치지 않는다)")
    void renameSelfCase() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "my book", null);

        JsonNode patched = expectJson(BookRequests.patch(user, bookId, Map.of("title", "My Book")), 200);

        assertThat(patched.get("title").asString()).isEqualTo("My Book");
    }

    @Test
    @DisplayName("LIB-06 제목 PATCH와 상태 PATCH를 동시에 × 10회 → 모두 200이고 둘 다 반영된다")
    void concurrentPatchesBothApply() {
        TestUser user = signUp();
        for (int round = 0; round < 10; round++) {
            String bookId = BookRequests.addId(user, "동시 고치기 " + round, "저자");
            String newTitle = "고친 제목 " + round;
            List<Map<String, Object>> bodies = List.of(Map.of("title", newTitle), Map.of("status", "finished"));

            List<ApiResponse> responses =
                    Concurrently.run(2, i -> ApiResponse.of(BookRequests.patch(user, bookId, bodies.get(i))));

            assertThat(responses)
                    .as("round %d", round)
                    .allSatisfy(r -> assertThat(r.status()).isEqualTo(200));
            JsonNode book = expectJson(BookRequests.get(user, bookId), 200);
            assertThat(book.get("title").asString()).as("round %d", round).isEqualTo(newTitle);
            assertThat(book.get("status").asString()).as("round %d", round).isEqualTo("finished");
            assertThat(book.get("author").asString()).isEqualTo("저자");
        }
    }

    @Test
    @DisplayName("LIB-06 서로 다른 두 책을 같은 제목으로 동시에 바꾸면 × 10회 → 한쪽만 200, 다른 쪽은 409 BOOK_DUPLICATE이고 그 책은 그대로")
    void concurrentRenamesToSameTitle() {
        TestUser user = signUp();
        for (int round = 0; round < 10; round++) {
            List<String> bookIds =
                    List.of(BookRequests.addId(user, "가 " + round, null), BookRequests.addId(user, "나 " + round, null));
            String target = "같아질 제목 " + round;

            List<ApiResponse> responses = Concurrently.run(
                    2, i -> ApiResponse.of(BookRequests.patch(user, bookIds.get(i), Map.of("title", target))));

            assertThat(responses.stream().map(ApiResponse::status).toList())
                    .as("round %d", round)
                    .containsExactlyInAnyOrder(200, 409);
            ApiResponse lost = responses.stream()
                    .filter(r -> r.status() == 409)
                    .findFirst()
                    .orElseThrow();
            assertThat(lost.body().get("code").asString()).isEqualTo("BOOK_DUPLICATE");
            String loser = bookIds.get(responses.indexOf(lost));
            assertThat(expectJson(BookRequests.get(user, loser), 200)
                            .get("title")
                            .asString())
                    .as("round %d", round)
                    .startsWith(loser.equals(bookIds.get(0)) ? "가 " : "나 ");
        }
    }

    @Test
    @DisplayName("LIB-06 status null, 숫자 제목, 객체가 아닌 본문이면 → 422 VALIDATION_FAILED, 책은 그대로")
    void malformedFields() {
        Map<String, Object> nullStatus = new HashMap<>();
        nullStatus.put("status", null);
        expectUnchanged(nullStatus, 422, "VALIDATION_FAILED");
        expectUnchanged(Map.of("title", 42), 422, "VALIDATION_FAILED");
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "배열 본문", null);

        expectError(
                user.api()
                        .patch()
                        .uri("/books/{bookId}", bookId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(List.of("title"))
                        .exchange(),
                422,
                "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-06 다른 사용자의 책을 고치면 → 404 NOT_FOUND, 그 책은 그대로")
    void otherUsersBook() {
        TestUser owner = signUp();
        String bookId = BookRequests.addId(owner, "남의 책", "저자");
        JsonNode before = expectJson(BookRequests.get(owner, bookId), 200);

        expectHiddenFromOtherUser(
                signUp(),
                c -> c.patch()
                        .uri("/books/{bookId}", bookId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("title", "가로챈 제목", "status", "finished"))
                        .exchange());

        assertThat(expectJson(BookRequests.get(owner, bookId), 200)).isEqualTo(before);
    }

    @Test
    @DisplayName("LIB-06 없는 책 ID면 → 404 NOT_FOUND")
    void unknownBook() {
        expectError(BookRequests.patch(signUp(), "bk_00000000000000000000", Map.of("title", "없는 책")), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("LIB-06 로그인하지 않으면 → 401 UNAUTHORIZED")
    void loginRequired() {
        String bookId = BookRequests.addId(signUp(), "로그인 확인", null);

        expectLoginRequired(
                api(),
                c -> c.patch()
                        .uri("/books/{bookId}", bookId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("title", "x"))
                        .exchange());
    }

    /** 책을 하나 만들어 이 본문으로 고치면 그 에러이고, 책은 고치기 전과 같다 */
    private void expectUnchanged(Map<String, Object> body, int status, String code) {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "그대로일 책", "그대로 저자");
        JsonNode before = expectJson(BookRequests.get(user, bookId), 200);

        expectError(BookRequests.patch(user, bookId, body), status, code);

        assertThat(expectJson(BookRequests.get(user, bookId), 200)).isEqualTo(before);
    }

    private static JsonNode library(TestUser user) {
        return expectJson(user.api().get().uri("/library").exchange(), 200);
    }
}
