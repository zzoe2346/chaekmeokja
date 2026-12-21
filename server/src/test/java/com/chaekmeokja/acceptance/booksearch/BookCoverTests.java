package com.chaekmeokja.acceptance.booksearch;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.BookSearchTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 책 찾기에서 고른 책을 {@code POST /books}로 더하면 ISBN·출판사·표지 주소를 함께 둔다. 응답은 {@code coverUrl}을 준다.
 */
class BookCoverTests extends BookSearchTest {

    private static final String COVER = "https://search1.kakaocdn.net/thumb/R120x174/cover.jpg";

    private static RestTestClient.ResponseSpec add(TestUser user, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/books")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    private static Map<String, Object> picked(String title, String coverUrl) {
        Map<String, Object> body = new HashMap<>();
        body.put("title", title);
        body.put("author", "제임스 클리어");
        body.put("isbn", "9791162540640");
        body.put("publisher", "비즈니스북스");
        body.put("coverUrl", coverUrl);
        return body;
    }

    private static JsonNode readingBook(JsonNode library, String bookId) {
        for (JsonNode book : library.get("readingBooks")) {
            if (book.get("id").asString().equals(bookId)) {
                return book;
            }
        }
        throw new AssertionError("서재에 " + bookId + "가 없다");
    }

    @Test
    @DisplayName(
            "고른 책을 표지·ISBN·출판사와 함께 더하면 → 201 coverUrl, GET /books·GET /library·GET /books/{id}도 coverUrl / 대조: 직접 넣은 책은 coverUrl 키 없음")
    void storesCover() {
        TestUser user = signUp();

        JsonNode added = expectJson(add(user, picked("아주 작은 습관의 힘", COVER)), 201);
        String bookId = added.get("id").asString();
        assertThat(added.get("coverUrl").asString()).isEqualTo(COVER);

        JsonNode plain = expectJson(add(user, Map.of("title", "직접 넣은 책")), 201);
        assertThat(plain.has("coverUrl")).isFalse();

        JsonNode list = expectJson(user.api().get().uri("/books").exchange(), 200);
        for (JsonNode book : list.get("items")) {
            if (book.get("id").asString().equals(bookId)) {
                assertThat(book.get("coverUrl").asString()).isEqualTo(COVER);
            } else {
                assertThat(book.has("coverUrl")).as("직접 넣은 책").isFalse();
            }
        }
        assertThat(list.get("items").size()).isEqualTo(2);

        JsonNode library = expectJson(user.api().get().uri("/library").exchange(), 200);
        assertThat(readingBook(library, bookId).get("coverUrl").asString()).isEqualTo(COVER);
        assertThat(readingBook(library, plain.get("id").asString()).has("coverUrl"))
                .isFalse();

        JsonNode detail = expectJson(user.api().get().uri("/books/{id}", bookId).exchange(), 200);
        assertThat(detail.get("coverUrl").asString()).isEqualTo(COVER);
    }

    @Test
    @DisplayName("다른 사용자가 같은 책을 표지 없이 더하면 → 그 사용자의 책은 coverUrl 키 없음, 앞 사용자의 표지는 그대로")
    void otherUserUnaffected() {
        TestUser owner = signUp();
        TestUser other = signUp();
        String ownerBook =
                expectJson(add(owner, picked("같은 책", COVER)), 201).get("id").asString();

        JsonNode othersBook = expectJson(add(other, Map.of("title", "같은 책", "author", "제임스 클리어")), 201);

        assertThat(othersBook.has("coverUrl")).isFalse();
        JsonNode library = expectJson(other.api().get().uri("/library").exchange(), 200);
        assertThat(readingBook(library, othersBook.get("id").asString()).has("coverUrl"))
                .isFalse();
        JsonNode ownerDetail =
                expectJson(owner.api().get().uri("/books/{id}", ownerBook).exchange(), 200);
        assertThat(ownerDetail.get("coverUrl").asString()).isEqualTo(COVER);
        expectError(other.api().get().uri("/books/{id}", ownerBook).exchange(), 404, "NOT_FOUND");
    }

    @ParameterizedTest
    @ValueSource(
            strings = {"http://t1.daumcdn.net/cover.jpg", "표지", "javascript:alert(1)", "/relative/cover.jpg", "https://"
            })
    @DisplayName("표지 주소가 절대 https 주소가 아니면 → 422 VALIDATION_FAILED details.fields.coverUrl, 책을 넣지 않는다 / 대조: https는 201")
    void rejectsNonHttpsCover(String coverUrl) {
        TestUser user = signUp();

        JsonNode error = expectError(add(user, picked("표지 틀린 책", coverUrl)), 422, "VALIDATION_FAILED");
        assertThat(error.get("details").get("fields").has("coverUrl")).isTrue();
        assertThat(expectJson(user.api().get().uri("/books").exchange(), 200)
                        .get("items")
                        .size())
                .isZero();

        expectJson(add(user, picked("표지 틀린 책", COVER)), 201);
    }

    @Test
    @DisplayName("표지 주소가 501자면 → 422 VALIDATION_FAILED / 대조: 500자는 201")
    void coverUrlLength() {
        TestUser user = signUp();
        String prefix = "https://cdn.example.com/";

        expectError(add(user, picked("긴 표지", prefix + "a".repeat(501 - prefix.length()))), 422, "VALIDATION_FAILED");

        JsonNode book = expectJson(add(user, picked("긴 표지", prefix + "a".repeat(500 - prefix.length()))), 201);
        assertThat(book.get("coverUrl").asString()).hasSize(500);
    }

    @Test
    @DisplayName("ISBN이 21자거나 출판사가 101자면 → 422 VALIDATION_FAILED 그 칸 / 대조: 20자·100자는 201")
    void isbnAndPublisherLength() {
        TestUser user = signUp();
        Map<String, Object> longIsbn = picked("긴 ISBN", COVER);
        longIsbn.put("isbn", "1".repeat(21));
        Map<String, Object> longPublisher = picked("긴 출판사", COVER);
        longPublisher.put("publisher", "가".repeat(101));

        assertThat(expectError(add(user, longIsbn), 422, "VALIDATION_FAILED")
                        .get("details")
                        .get("fields")
                        .has("isbn"))
                .isTrue();
        assertThat(expectError(add(user, longPublisher), 422, "VALIDATION_FAILED")
                        .get("details")
                        .get("fields")
                        .has("publisher"))
                .isTrue();

        longIsbn.put("isbn", "1".repeat(20));
        longPublisher.put("publisher", "가".repeat(100));
        expectJson(add(user, longIsbn), 201);
        expectJson(add(user, longPublisher), 201);
    }
}
