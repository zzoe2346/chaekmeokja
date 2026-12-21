package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 서랍의 세션에 책 고르기({@code PATCH /sessions/{sessionId}/book}).
 */
class DrawerChooseBookTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "사진 있는 책 없는 세션(reviewing)에 내 책 → 200, bookId가 그 책·status reviewing, GET /sessions/{id}도 그 책 / 남이 고르면 404, 세션은 책 없음 그대로")
    void ownerChoosesBook() {
        TestUser owner = signUp();
        String sessionId = DrawerRequests.startWithoutBook(owner);
        DrawerRequests.registerPhoto(owner, sessionId, 1);
        expectJson(DrawerRequests.end(owner, sessionId), 200);
        String bookId = DrawerRequests.addBook(owner, "고를 책");
        TestUser stranger = signUp();
        String strangersBook = DrawerRequests.addBook(stranger, "남의 서재 책");

        expectHiddenFromOtherUser(
                stranger, c -> DrawerRequests.chooseBook(c, sessionId, Map.of("bookId", strangersBook)));
        assertThat(new DrawerRows(dataSource).sessionBookId(sessionId)).isNull();

        JsonNode chosen = expectJson(DrawerRequests.chooseBook(owner, sessionId, bookId), 200);
        assertThat(chosen.get("id").asString()).isEqualTo(sessionId);
        assertThat(chosen.get("bookId").asString()).isEqualTo(bookId);
        assertThat(chosen.get("status").asString()).isEqualTo("reviewing");
        assertThat(expectJson(DrawerRequests.get(owner.api(), sessionId), 200)
                        .get("bookId")
                        .asString())
                .isEqualTo(bookId);
    }

    @Test
    @DisplayName("남의 책을 고르면 → 404 NOT_FOUND, 세션은 책 없음 그대로 / 없는 세션 → 404 / 대조: 내 책이면 200")
    void otherUsersBookOrMissingSession() {
        TestUser user = signUp();
        String sessionId = DrawerRequests.startWithoutBook(user);
        String othersBook = DrawerRequests.addBook(signUp(), "남의 책");

        expectError(DrawerRequests.chooseBook(user, sessionId, othersBook), 404, "NOT_FOUND");
        assertThat(new DrawerRows(dataSource).sessionBookId(sessionId)).isNull();
        expectError(
                DrawerRequests.chooseBook(user, "se_00000000000000000000", DrawerRequests.addBook(user, "있는 책")),
                404,
                "NOT_FOUND");

        expectJson(DrawerRequests.chooseBook(user, sessionId, DrawerRequests.addBook(user, "내 책")), 200);
    }

    @Test
    @DisplayName("이미 책을 고른 세션에 다시 → 409 SESSION_BOOK_ALREADY_SET, 처음 책 그대로 / 책으로 시작한 세션 → 409 SESSION_BOOK_ALREADY_SET")
    void bookAlreadySet() {
        TestUser user = signUp();
        String first = DrawerRequests.addBook(user, "처음 고른 책");
        String second = DrawerRequests.addBook(user, "나중에 고른 책");
        String sessionId = DrawerRequests.startWithoutBook(user);
        expectJson(DrawerRequests.chooseBook(user, sessionId, first), 200);

        expectError(DrawerRequests.chooseBook(user, sessionId, second), 409, "SESSION_BOOK_ALREADY_SET");
        assertThat(new DrawerRows(dataSource).sessionBookId(sessionId)).isEqualTo(first);

        String bookSession = DrawerRequests.startWithBook(user, second);
        expectError(DrawerRequests.chooseBook(user, bookSession, first), 409, "SESSION_BOOK_ALREADY_SET");
        assertThat(new DrawerRows(dataSource).sessionBookId(bookSession)).isEqualTo(second);
    }

    @Test
    @DisplayName("사진 없이 끝난(done) 책 없는 세션 → 409 SESSION_CLOSED, 책 없음 그대로 / 대조: 사진 있게 끝난(reviewing) 세션 → 200")
    void doneSessionIsClosed() {
        TestUser user = signUp();
        String bookId = DrawerRequests.addBook(user, "끝난 세션에 고를 책");
        String empty = DrawerRequests.startWithoutBook(user);
        assertThat(expectJson(DrawerRequests.end(user, empty), 200)
                        .get("status")
                        .asString())
                .isEqualTo("done");

        expectError(DrawerRequests.chooseBook(user, empty, bookId), 409, "SESSION_CLOSED");
        assertThat(new DrawerRows(dataSource).sessionBookId(empty)).isNull();

        String withPhoto = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, withPhoto, 1);
        expectJson(DrawerRequests.end(user, withPhoto), 200);
        expectJson(DrawerRequests.chooseBook(user, withPhoto, bookId), 200);
    }

    @Test
    @DisplayName("아직 열린 책 없는 세션에 고르면 → 200, 그 자리에서 끝나 reviewing / 열린 책 세션이 따로 있어도 200, 서재 openSession은 그 책 세션 그대로")
    void openBookLessSessionEndsWhenChosen() {
        TestUser user = signUp();
        String readingBook = DrawerRequests.addBook(user, "지금 읽는 책");
        String bookSession = DrawerRequests.startWithBook(user, readingBook);
        String sessionId = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, sessionId, 1);

        JsonNode chosen = expectJson(DrawerRequests.chooseBook(user, sessionId, readingBook), 200);

        assertThat(chosen.get("status").asString()).isEqualTo("reviewing");
        assertThat(chosen.get("endedAt").isNull()).isFalse();
        assertThat(expectJson(DrawerRequests.library(user), 200)
                        .get("openSession")
                        .get("id")
                        .asString())
                .isEqualTo(bookSession);
    }

    @Test
    @DisplayName("bookId 없음·빈 값 → 422 VALIDATION_FAILED / 토큰 없음 → 401 / 대조: 맞는 bookId → 200")
    void invalidBody() {
        TestUser user = signUp();
        String sessionId = DrawerRequests.startWithoutBook(user);

        expectError(DrawerRequests.chooseBook(user.api(), sessionId, Map.of()), 422, "VALIDATION_FAILED");
        expectError(DrawerRequests.chooseBook(user, sessionId, ""), 422, "VALIDATION_FAILED");
        expectLoginRequired(api(), c -> DrawerRequests.chooseBook(c, sessionId, Map.of("bookId", "bk_x")));

        expectJson(DrawerRequests.chooseBook(user, sessionId, DrawerRequests.addBook(user, "맞는 책")), 200);
    }

    @Test
    @DisplayName(
            "같은 세션에 다른 책 둘을 동시에 고르면(둘 다 세션 행을 기다린 뒤) → 하나만 200, 다른 하나 409 SESSION_BOOK_ALREADY_SET, 세션의 책은 200을 받은 쪽")
    void concurrentChoiceOnlyOneWins() {
        for (int round = 0; round < 3; round++) {
            TestUser user = signUp();
            String sessionId = DrawerRequests.startWithoutBook(user);
            DrawerRequests.registerPhoto(user, sessionId, 1);
            expectJson(DrawerRequests.end(user, sessionId), 200);
            List<String> books = List.of(
                    DrawerRequests.addBook(user, "동시 " + round + " 가"),
                    DrawerRequests.addBook(user, "동시 " + round + " 나"));

            List<ApiResponse> responses = SessionRowLock.run(
                    dataSource,
                    sessionId,
                    2,
                    i -> ApiResponse.of(DrawerRequests.chooseBook(user, sessionId, books.get(i))));

            assertThat(responses)
                    .extracting(ApiResponse::status)
                    .as("round %d", round)
                    .containsExactlyInAnyOrder(200, 409);
            ApiResponse winner = responses.stream()
                    .filter(r -> r.status() == 200)
                    .findFirst()
                    .orElseThrow();
            ApiResponse loser = responses.stream()
                    .filter(r -> r.status() == 409)
                    .findFirst()
                    .orElseThrow();
            assertThat(loser.body().get("code").asString()).isEqualTo("SESSION_BOOK_ALREADY_SET");
            assertThat(new DrawerRows(dataSource).sessionBookId(sessionId))
                    .as("round %d", round)
                    .isEqualTo(winner.body().get("bookId").asString());
        }
    }
}
