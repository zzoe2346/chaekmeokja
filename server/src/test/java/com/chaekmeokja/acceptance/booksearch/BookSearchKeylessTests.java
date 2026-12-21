package com.chaekmeokja.acceptance.booksearch;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.BookSearchKeylessTest;
import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 카카오 키 없이 띄운 서버. 서버는 뜨고 책 찾기만 503이다. 키가 있는 장면은 {@link BookSearchTests}.
 */
class BookSearchKeylessTests extends BookSearchKeylessTest {

    @Test
    @DisplayName(
            "카카오 키가 없으면 → 책 찾기 503 BOOK_SEARCH_UNAVAILABLE, 카카오를 부르지 않고 app-config bookSearchEnabled false / 대조: 책 직접 추가는 201")
    void keyless() {
        TestUser user = signUp();

        expectError(
                NoRetryApi.of(user)
                        .get()
                        .uri(b -> b.path("/books/search")
                                .queryParam("query", "습관")
                                .build())
                        .exchange(),
                503,
                "BOOK_SEARCH_UNAVAILABLE");
        assertThat(kakao().requests()).isEmpty();

        JsonNode config = expectJson(api().get().uri("/app-config").exchange(), 200);
        assertThat(config.get("bookSearchEnabled").isBoolean()).isTrue();
        assertThat(config.get("bookSearchEnabled").asBoolean()).isFalse();

        expectJson(
                user.api()
                        .post()
                        .uri("/books")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("title", "직접 넣은 책"))
                        .exchange(),
                201);
    }
}
