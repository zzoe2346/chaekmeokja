package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 책 없는 세션 만들기({@code POST /sessions}에 bookId 없이). 책 없는 세션은 "열린 세션 하나" 규칙에서 빠진다.
 */
class DrawerStartSessionTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "bookId 없이 POST /sessions → 201, bookId null·status open·photoCount 0 / GET /sessions/{id}도 bookId null / 남이 보면 404")
    void startWithoutBook() {
        TestUser user = signUp();

        JsonNode created = expectJson(DrawerRequests.start(user, Map.of()), 201);

        assertThat(created.get("bookId").isNull()).isTrue();
        assertThat(created.get("status").asString()).isEqualTo("open");
        assertThat(created.get("photoCount").asInt()).isZero();
        String sessionId = created.get("id").asString();
        JsonNode got = expectJson(DrawerRequests.get(user.api(), sessionId), 200);
        assertThat(got.get("bookId").isNull()).isTrue();
        expectHiddenFromOtherUser(signUp(), c -> DrawerRequests.get(c, sessionId));
    }

    @Test
    @DisplayName("책 세션이 열려 있어도 책 없는 세션 → 201 / 책 없는 세션이 열려 있어도 책 세션 시작 → 201 / 대조: 책 세션 두 번째는 409 SESSION_ALREADY_OPEN")
    void bookLessSessionsAreOutsideOneOpenRule() {
        TestUser user = signUp();
        String first = DrawerRequests.addBook(user, "먼저 읽는 책");
        String second = DrawerRequests.addBook(user, "다음 책");

        // 책 없는 세션 둘을 먼저 열어 둔다
        DrawerRequests.startWithoutBook(user);
        DrawerRequests.startWithoutBook(user);
        String bookSession = DrawerRequests.startWithBook(user, first);
        expectJson(DrawerRequests.start(user, Map.of()), 201);

        JsonNode conflict =
                expectError(DrawerRequests.start(user, Map.of("bookId", second)), 409, "SESSION_ALREADY_OPEN");
        assertThat(conflict.get("details").get("sessionId").asString()).isEqualTo(bookSession);
    }

    @Test
    @DisplayName("책 없는 세션만 열려 있으면 서재 openSession null / 책 세션을 열면 openSession은 그 책 세션")
    void libraryOpenSessionIgnoresBookLess() {
        TestUser user = signUp();
        DrawerRequests.startWithoutBook(user);

        assertThat(expectJson(DrawerRequests.library(user), 200)
                        .get("openSession")
                        .isNull())
                .isTrue();

        String bookId = DrawerRequests.addBook(user, "서재에 보일 책");
        String bookSession = DrawerRequests.startWithBook(user, bookId);
        DrawerRequests.startWithoutBook(user);
        JsonNode open = expectJson(DrawerRequests.library(user), 200).get("openSession");
        assertThat(open.get("id").asString()).isEqualTo(bookSession);
        assertThat(open.get("bookId").asString()).isEqualTo(bookId);
    }

    @Test
    @DisplayName("bookId가 빈 값·모양이 틀리면 → 422 VALIDATION_FAILED (빠진 것과 다르다) / 대조: 빠지면 201")
    void emptyBookIdIsStillInvalid() {
        TestUser user = signUp();

        expectError(DrawerRequests.start(user, Map.of("bookId", "")), 422, "VALIDATION_FAILED");
        expectError(DrawerRequests.start(user, Map.of("bookId", "책")), 422, "VALIDATION_FAILED");
        expectJson(DrawerRequests.start(user, Map.of()), 201);
    }
}
