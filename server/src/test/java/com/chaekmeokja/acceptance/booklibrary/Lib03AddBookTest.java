package com.chaekmeokja.acceptance.booklibrary;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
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
import java.util.UUID;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * LIB-03 사용자는 제목과 저자를 입력해 책을 추가한다. {@code POST /books}.
 */
class Lib03AddBookTest extends AcceptanceTest {

    @Test
    @DisplayName("LIB-03 제목과 저자를 보내면 → 201과 책 한 권의 모양, GET /books/{id}와 같은 칸")
    void addsBook() {
        TestUser user = signUp();

        JsonNode book = expectJson(BookRequests.add(user, "  아주 작은 습관의 힘 ", " 제임스 클리어 "), 201);

        assertThat(book.get("id").asString()).matches("bk_[0-9A-Za-z]{20}");
        assertThat(book.get("title").asString()).isEqualTo("아주 작은 습관의 힘");
        assertThat(book.get("author").asString()).isEqualTo("제임스 클리어");
        assertThat(book.get("status").asString()).isEqualTo("reading");
        assertThat(book.get("highlightCount").asInt()).isZero();
        assertThat(book.has("lastReadAt")).isTrue();
        assertThat(book.get("lastReadAt").isNull()).isTrue();
        assertThat(book.get("createdAt").asString()).isEqualTo("2026-11-02T00:00:00Z");
        JsonNode detail = expectJson(BookRequests.get(user, book.get("id").asString()), 200);
        for (String field : List.of("id", "title", "author", "status", "highlightCount", "lastReadAt", "createdAt")) {
            assertThat(detail.get(field)).as(field).isEqualTo(book.get(field));
        }
    }

    @Test
    @DisplayName("LIB-03 저자를 보내지 않으면 → 201, author 키가 있고 null")
    void authorMissing() {
        TestUser user = signUp();

        JsonNode book = expectJson(BookRequests.add(user, "제목만", null), 201);

        assertThat(book.has("author")).isTrue();
        assertThat(book.get("author").isNull()).isTrue();
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "   "})
    @DisplayName("LIB-03 저자가 빈 문자열이나 공백만이면 → 201, author null")
    void authorBlank(String author) {
        TestUser user = signUp();

        JsonNode book = expectJson(BookRequests.add(user, "저자 빈 값", author), 201);

        assertThat(book.get("author").isNull()).isTrue();
    }

    @Test
    @DisplayName("LIB-03 저자 null을 보내면 → 201, author null")
    void authorNull() {
        TestUser user = signUp();
        Map<String, Object> body = new HashMap<>();
        body.put("title", "저자 null");
        body.put("author", null);

        JsonNode book = expectJson(BookRequests.add(user, body), 201);

        assertThat(book.get("author").isNull()).isTrue();
    }

    @Test
    @DisplayName("LIB-03 제목 100자(영문·한글)와 저자 100자는 → 201")
    void maxLengthsPass() {
        TestUser user = signUp();

        expectJson(BookRequests.add(user, "a".repeat(100), "b".repeat(100)), 201);
        JsonNode korean = expectJson(BookRequests.add(user, "가".repeat(100), "나".repeat(100)), 201);

        assertThat(korean.get("title").asString()).hasSize(100);
        assertThat(korean.get("author").asString()).hasSize(100);
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "   "})
    @DisplayName("LIB-03 제목이 빈 값이거나 공백만이면 → 422 VALIDATION_FAILED")
    void titleBlank(String title) {
        expectError(BookRequests.add(signUp(), title, "저자"), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-03 제목이 없거나 null이면 → 422 VALIDATION_FAILED")
    void titleMissing() {
        TestUser user = signUp();
        Map<String, Object> nullTitle = new HashMap<>();
        nullTitle.put("title", null);

        expectError(BookRequests.add(user, Map.of("author", "저자")), 422, "VALIDATION_FAILED");
        expectError(BookRequests.add(user, nullTitle), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-03 제목 101자(한글)면 → 422 VALIDATION_FAILED")
    void titleTooLong() {
        expectError(BookRequests.add(signUp(), "가".repeat(101), null), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-03 저자 101자면 → 422 VALIDATION_FAILED")
    void authorTooLong() {
        expectError(BookRequests.add(signUp(), "제목", "가".repeat(101)), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("LIB-03 앞뒤 공백만 다른 같은 책(\" 책 \"·\"책\")은 → 409 BOOK_DUPLICATE와 기존 bookId")
    void duplicateBySpaces() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, " 책 ", "저자");

        JsonNode error = expectError(BookRequests.add(user, "책", "저자"), 409, "BOOK_DUPLICATE");

        assertThat(error.get("details").get("bookId").asString()).isEqualTo(bookId);
    }

    @Test
    @DisplayName("LIB-03 대소문자만 다른 같은 책(\"Book\"·\"book\", 저자도)은 → 409 BOOK_DUPLICATE와 기존 bookId")
    void duplicateByCase() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "Book", "Author");

        JsonNode error = expectError(BookRequests.add(user, "book", "AUTHOR"), 409, "BOOK_DUPLICATE");

        assertThat(error.get("details").get("bookId").asString()).isEqualTo(bookId);
    }

    @Test
    @DisplayName("LIB-03 저자 없음과 저자 빈 문자열은 같은 책 → 409 BOOK_DUPLICATE와 기존 bookId")
    void duplicateWithoutAuthor() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "저자 없는 책", null);

        JsonNode error = expectError(BookRequests.add(user, "저자 없는 책", ""), 409, "BOOK_DUPLICATE");

        assertThat(error.get("details").get("bookId").asString()).isEqualTo(bookId);
    }

    @Test
    @DisplayName("LIB-03 같은 문자를 다르게 조합한 제목(NFD·NFC)은 같은 책 → 409 BOOK_DUPLICATE")
    void duplicateByNormalization() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "한글", null); // NFC
        String decomposed = "한글"; // 같은 글자의 NFD

        JsonNode error = expectError(BookRequests.add(user, decomposed, null), 409, "BOOK_DUPLICATE");

        assertThat(error.get("details").get("bookId").asString()).isEqualTo(bookId);
    }

    @Test
    @DisplayName("LIB-03 가운데 공백이 다르면 다른 책 → 201")
    void innerSpacesDiffer() {
        TestUser user = signUp();
        BookRequests.addId(user, "작은 습관", null);

        expectJson(BookRequests.add(user, "작은  습관", null), 201);
    }

    @Test
    @DisplayName("LIB-03 제목이 같고 저자만 다르면 다른 책 → 201")
    void differentAuthor() {
        TestUser user = signUp();
        BookRequests.addId(user, "같은 제목", "저자 하나");

        expectJson(BookRequests.add(user, "같은 제목", "저자 둘"), 201);
        expectJson(BookRequests.add(user, "같은 제목", null), 201);
    }

    @Test
    @DisplayName("LIB-03 다른 사용자가 같은 책을 가져도 → 201")
    void otherUsersBookDoesNotCount() {
        TestUser owner = signUp();
        TestUser other = signUp();
        BookRequests.addId(owner, "모두의 책", "저자");

        expectJson(BookRequests.add(other, "모두의 책", "저자"), 201);
    }

    @Test
    @DisplayName("LIB-03 같은 책 POST 다섯 개를 동시에 × 10회 → 매번 201은 한 번, 나머지는 409 BOOK_DUPLICATE와 그 책 ID")
    void concurrentAddsMakeOneBook() {
        TestUser user = signUp();
        for (int round = 0; round < 10; round++) {
            String title = "동시 " + UUID.randomUUID();

            List<ApiResponse> responses = Concurrently.run(5, i -> ApiResponse.of(BookRequests.add(user, title, "저자")));

            List<ApiResponse> created =
                    responses.stream().filter(r -> r.status() == 201).toList();
            assertThat(created).as("round %d", round).hasSize(1);
            String bookId = created.get(0).body().get("id").asString();
            for (ApiResponse r : responses) {
                if (r.status() != 201) {
                    assertThat(r.status()).as("round %d", round).isEqualTo(409);
                    assertThat(r.body().get("code").asString()).isEqualTo("BOOK_DUPLICATE");
                    assertThat(r.body().get("details").get("bookId").asString()).isEqualTo(bookId);
                }
            }
        }
    }

    @Test
    @DisplayName("LIB-03 로그인하지 않으면 → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/books")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("title", "책"))
                        .exchange());
    }
}
