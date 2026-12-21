package com.chaekmeokja.acceptance.booklibrary;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * LIB-04 사용자는 책 하나를 모아 본다. {@code GET /books/{bookId}}.
 */
class Lib04BookDetailTest extends AcceptanceTest {

    @Test
    @DisplayName("LIB-04 책 상세는 → 200, 책 정보와 sessions [], highlightCount 0, actionCount 0(2.2.0 앱 호환), lastReadAt null")
    void detail() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "상세 볼 책", "저자");

        JsonNode book = expectJson(BookRequests.get(user, bookId), 200);

        assertThat(book.get("id").asString()).isEqualTo(bookId);
        assertThat(book.get("title").asString()).isEqualTo("상세 볼 책");
        assertThat(book.get("author").asString()).isEqualTo("저자");
        assertThat(book.get("status").asString()).isEqualTo("reading");
        assertThat(book.get("sessions").isArray()).isTrue();
        assertThat(book.get("sessions")).isEmpty();
        assertThat(book.get("highlightCount").asInt()).isZero();
        assertThat(book.get("actionCount").asInt()).isZero();
        assertThat(book.has("lastReadAt")).isTrue();
        assertThat(book.get("lastReadAt").isNull()).isTrue();
        assertThat(book.get("createdAt").asString()).isEqualTo("2026-11-02T00:00:00Z");
    }

    @Test
    @DisplayName("LIB-04 다른 사용자의 책 ID로 조회하면 → 404 NOT_FOUND")
    void otherUsersBook() {
        TestUser owner = signUp();
        String bookId = BookRequests.addId(owner, "남의 책", null);

        expectHiddenFromOtherUser(
                signUp(), c -> c.get().uri("/books/{bookId}", bookId).exchange());

        expectJson(BookRequests.get(owner, bookId), 200);
    }

    @Test
    @DisplayName("LIB-04 없는 책 ID(모양이 맞는 것, 틀린 것)로 조회하면 → 404 NOT_FOUND")
    void unknownBook() {
        TestUser user = signUp();

        expectError(BookRequests.get(user, "bk_00000000000000000000"), 404, "NOT_FOUND");
        expectError(BookRequests.get(user, "not-a-book"), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("LIB-04 로그인하지 않으면 → 401 UNAUTHORIZED")
    void loginRequired() {
        String bookId = BookRequests.addId(signUp(), "로그인 확인", null);

        expectLoginRequired(api(), c -> c.get().uri("/books/{bookId}", bookId).exchange());
    }
}
