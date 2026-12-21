package com.chaekmeokja.acceptance.booksearch;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.FakeKakaoBooks.document;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.BookSearchTest;
import com.chaekmeokja.acceptance.support.FakeKakaoBooks;
import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 책 찾기 {@code GET /books/search?query=}. 서버가 카카오 키로 제목을 찾아 고를 책을 준다.
 */
class BookSearchTests extends BookSearchTest {

    private static RestTestClient.ResponseSpec search(RestTestClient client, String query) {
        return client.get()
                .uri(b -> b.path("/books/search").queryParam("query", query).build())
                .exchange();
    }

    @Test
    @DisplayName("제목으로 찾으면 → 200, 카카오 칸을 옮기고(ISBN13 먼저, 빈 값 뺌, http 표지는 https) KakaoAK 키로 부른다")
    void mapsKakaoDocuments() {
        TestUser user = signUp();
        kakao().answer(List.of(
                document(
                        "아주 작은 습관의 힘",
                        List.of("제임스 클리어"),
                        "비즈니스북스",
                        "1162540640 9791162540640",
                        "https://search1.kakaocdn.net/thumb/R120x174/cover1.jpg"),
                document(
                        "ISBN10만 있는 책",
                        List.of("", "저자 둘"),
                        "",
                        "8937460777 ",
                        "http://t1.daumcdn.net/lbook/image/cover2.jpg"),
                document("표지 없는 책", List.of(), "출판사", "", "")));

        JsonNode body = expectJson(search(user.api(), "  습관  "), 200);

        JsonNode items = body.get("items");
        assertThat(items.size()).isEqualTo(3);
        JsonNode first = items.get(0);
        assertThat(first.get("title").asString()).isEqualTo("아주 작은 습관의 힘");
        assertThat(first.get("authors").get(0).asString()).isEqualTo("제임스 클리어");
        assertThat(first.get("publisher").asString()).isEqualTo("비즈니스북스");
        assertThat(first.get("isbn").asString()).isEqualTo("9791162540640");
        assertThat(first.get("coverUrl").asString())
                .isEqualTo("https://search1.kakaocdn.net/thumb/R120x174/cover1.jpg");

        JsonNode second = items.get(1);
        assertThat(second.get("authors").size()).isEqualTo(1);
        assertThat(second.get("authors").get(0).asString()).isEqualTo("저자 둘");
        assertThat(second.has("publisher")).as("빈 출판사는 키 없음").isFalse();
        assertThat(second.get("isbn").asString()).isEqualTo("8937460777");
        assertThat(second.get("coverUrl").asString()).isEqualTo("https://t1.daumcdn.net/lbook/image/cover2.jpg");

        JsonNode third = items.get(2);
        assertThat(third.get("authors").isArray()).isTrue();
        assertThat(third.get("authors").size()).isZero();
        assertThat(third.has("isbn")).isFalse();
        assertThat(third.has("coverUrl")).isFalse();

        List<FakeKakaoBooks.Request> requests = kakao().requests();
        assertThat(requests).hasSize(1);
        assertThat(requests.get(0).authorization()).isEqualTo("KakaoAK " + FakeKakaoBooks.API_KEY);
        assertThat(requests.get(0).query().get("query")).isEqualTo("습관");
        assertThat(requests.get(0).query().get("size")).isEqualTo("10");
    }

    @Test
    @DisplayName("검색어가 비었거나 공백뿐이면 → 422 VALIDATION_FAILED, 카카오를 부르지 않는다 / 대조: 한 글자는 200")
    void emptyQuery() {
        TestUser user = signUp();

        expectError(search(user.api(), "   "), 422, "VALIDATION_FAILED");
        expectError(user.api().get().uri("/books/search").exchange(), 422, "VALIDATION_FAILED");
        assertThat(kakao().requests()).isEmpty();

        expectJson(search(user.api(), "책"), 200);
        assertThat(kakao().requests()).hasSize(1);
    }

    @Test
    @DisplayName("검색어가 101자면 → 422 VALIDATION_FAILED / 대조: 100자는 200")
    void tooLongQuery() {
        TestUser user = signUp();

        JsonNode error = expectError(search(user.api(), "가".repeat(101)), 422, "VALIDATION_FAILED");
        assertThat(error.get("details").get("fields").has("query")).isTrue();
        assertThat(kakao().requests()).isEmpty();

        expectJson(search(user.api(), "가".repeat(100)), 200);
    }

    @Test
    @DisplayName("카카오가 500이면 → 503 BOOK_SEARCH_UNAVAILABLE, 한 번만 부른다 / 대조: 카카오가 살아나면 200")
    void kakaoFails() {
        TestUser user = signUp();
        kakao().fail(500);

        expectError(search(NoRetryApi.of(user), "습관"), 503, "BOOK_SEARCH_UNAVAILABLE");
        assertThat(kakao().requests()).hasSize(1);

        kakao().fail(0);
        expectJson(search(NoRetryApi.of(user), "습관"), 200);
    }

    @Test
    @DisplayName("카카오가 제한 시간 안에 답하지 않으면 → 503 BOOK_SEARCH_UNAVAILABLE")
    void kakaoTimesOut() {
        TestUser user = signUp();
        kakao().holdReplies();

        expectError(search(NoRetryApi.of(user), "습관"), 503, "BOOK_SEARCH_UNAVAILABLE");
        assertThat(kakao().requests()).hasSize(1);
    }

    @Test
    @DisplayName("1분에 31번째 찾기면 → 429 RATE_LIMITED와 Retry-After, 카카오는 30번 / 대조: 다른 사용자는 200, 1분 뒤 같은 사용자도 200")
    void rateLimited() {
        TestUser user = signUp();
        TestUser other = signUp();
        for (int i = 0; i < 30; i++) {
            expectJson(search(NoRetryApi.of(user), "습관"), 200);
        }

        RestTestClient.ResponseSpec limited = search(NoRetryApi.of(user), "습관");
        limited.expectHeader().exists("Retry-After");
        expectError(limited, 429, "RATE_LIMITED");
        assertThat(kakao().requests()).hasSize(30);

        expectJson(search(NoRetryApi.of(other), "습관"), 200);

        clock().advance(Duration.ofMinutes(1));
        expectJson(search(NoRetryApi.of(user), "습관"), 200);
    }

    @Test
    @DisplayName("로그인하지 않고 찾으면 → 401 UNAUTHORIZED, 카카오를 부르지 않는다")
    void loginRequired() {
        expectError(search(api(), "습관"), 401, "UNAUTHORIZED");
        assertThat(kakao().requests()).isEmpty();
    }

    @Test
    @DisplayName("키가 있으면 → GET /app-config bookSearchEnabled true")
    void appConfigEnabled() {
        JsonNode config = expectJson(api().get().uri("/app-config").exchange(), 200);

        assertThat(config.get("bookSearchEnabled").isBoolean()).isTrue();
        assertThat(config.get("bookSearchEnabled").asBoolean()).isTrue();
    }
}
