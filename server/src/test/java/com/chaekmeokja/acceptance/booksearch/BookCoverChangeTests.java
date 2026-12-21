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
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 책 고치기({@code PATCH /books/{id}})에서 책 찾기로 다른 책을 고르면 표지 주소·ISBN·출판사를 함께 바꾼다.
 */
class BookCoverChangeTests extends BookSearchTest {

    private static final String OLD_COVER = "https://search1.kakaocdn.net/thumb/old.jpg";

    private static final String NEW_COVER = "https://search1.kakaocdn.net/thumb/new.jpg";

    private static RestTestClient.ResponseSpec patch(TestUser user, String bookId, Map<String, Object> body) {
        return user.api()
                .patch()
                .uri("/books/{id}", bookId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    private static String addPlain(TestUser user, String title) {
        JsonNode added = expectJson(
                user.api()
                        .post()
                        .uri("/books")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("title", title))
                        .exchange(),
                201);
        return added.get("id").asString();
    }

    @Test
    @DisplayName("직접 넣은 책에 고른 책의 표지·ISBN·출판사와 제목을 PATCH → 200 coverUrl 새 주소, GET /books/{id}도 / 대조: 제목만 PATCH하면 표지 그대로")
    void patchSetsCover() {
        TestUser user = signUp();
        String bookId = addPlain(user, "습관");

        Map<String, Object> picked = new HashMap<>();
        picked.put("title", "아주 작은 습관의 힘");
        picked.put("coverUrl", NEW_COVER);
        picked.put("isbn", "9791162540640");
        picked.put("publisher", "비즈니스북스");
        JsonNode changed = expectJson(patch(user, bookId, picked), 200);
        assertThat(changed.get("coverUrl").asString()).isEqualTo(NEW_COVER);
        assertThat(changed.get("title").asString()).isEqualTo("아주 작은 습관의 힘");

        // 대조군: 표지 칸을 보내지 않으면 그대로
        JsonNode renamed = expectJson(patch(user, bookId, Map.of("title", "습관의 힘")), 200);
        assertThat(renamed.get("coverUrl").asString()).isEqualTo(NEW_COVER);

        JsonNode detail = expectJson(user.api().get().uri("/books/{id}", bookId).exchange(), 200);
        assertThat(detail.get("coverUrl").asString()).isEqualTo(NEW_COVER);
    }

    @Test
    @DisplayName("표지가 있는 책에 coverUrl null을 PATCH → coverUrl 키 없음 / 대조: 다른 https 주소면 그 주소")
    void patchReplacesOrClearsCover() {
        TestUser user = signUp();
        String bookId = addPlain(user, "책");
        expectJson(patch(user, bookId, Map.of("coverUrl", OLD_COVER)), 200);

        // 대조군
        JsonNode replaced = expectJson(patch(user, bookId, Map.of("coverUrl", NEW_COVER)), 200);
        assertThat(replaced.get("coverUrl").asString()).isEqualTo(NEW_COVER);

        Map<String, Object> cleared = new HashMap<>();
        cleared.put("coverUrl", null);
        JsonNode none = expectJson(patch(user, bookId, cleared), 200);
        assertThat(none.has("coverUrl")).isFalse();
    }

    @Test
    @DisplayName("http 표지 주소를 PATCH → 422 VALIDATION_FAILED fields.coverUrl, 표지 그대로 / 대조: 남의 책 PATCH는 404")
    void patchRejectsHttpCover() {
        TestUser user = signUp();
        String bookId = addPlain(user, "책");
        expectJson(patch(user, bookId, Map.of("coverUrl", OLD_COVER)), 200);

        JsonNode error = expectError(
                patch(user, bookId, Map.of("coverUrl", "http://example.com/a.jpg")), 422, "VALIDATION_FAILED");
        assertThat(error.at("/details/fields/coverUrl").isMissingNode()).isFalse();
        JsonNode detail = expectJson(user.api().get().uri("/books/{id}", bookId).exchange(), 200);
        assertThat(detail.get("coverUrl").asString()).isEqualTo(OLD_COVER);

        // 대조군
        TestUser other = signUp();
        expectError(patch(other, bookId, Map.of("coverUrl", NEW_COVER)), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName(
            "표지가 있는 책에 publisher만 PATCH → GET /books/{id} publisher 새 값, coverUrl 그대로 / 대조: publisher 빈 문자열이면 publisher 키 없음")
    void patchPublisherOnly() {
        TestUser user = signUp();
        String bookId = addPlain(user, "책");
        expectJson(patch(user, bookId, Map.of("coverUrl", OLD_COVER)), 200);

        JsonNode changed = expectJson(patch(user, bookId, Map.of("publisher", "민음사")), 200);
        assertThat(changed.get("publisher").asString()).isEqualTo("민음사");
        assertThat(changed.get("coverUrl").asString()).isEqualTo(OLD_COVER);
        JsonNode detail = expectJson(user.api().get().uri("/books/{id}", bookId).exchange(), 200);
        assertThat(detail.get("publisher").asString()).isEqualTo("민음사");

        // 대조군
        JsonNode cleared = expectJson(patch(user, bookId, Map.of("publisher", "")), 200);
        assertThat(cleared.has("publisher")).isFalse();
        assertThat(cleared.get("coverUrl").asString()).isEqualTo(OLD_COVER);
    }
}
