package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 책 없는 세션이 책을 가정하는 화면(서재 정리할 독서, 책 상세, 기록, 결산)을 깨지 않는지.
 */
class DrawerElsewhereTest extends AcceptanceTest {

    @Test
    @DisplayName("책 없는 reviewing 세션은 서재 pending·pendingTotal에 없다 / 대조: 책 있는 reviewing 세션은 있다 / 책을 고르면 pending에 들어간다")
    void libraryPendingSkipsBookLess() {
        TestUser user = signUp();
        String bookId = DrawerRequests.addBook(user, "정리할 책");
        String bookSession = DrawerRequests.startWithBook(user, bookId);
        DrawerRequests.registerPhoto(user, bookSession, 1);
        expectJson(DrawerRequests.end(user, bookSession), 200);
        String drawerSession = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, drawerSession, 1);
        expectJson(DrawerRequests.end(user, drawerSession), 200);

        JsonNode library = expectJson(DrawerRequests.library(user), 200);
        assertThat(pendingIds(library)).containsExactly(bookSession);
        assertThat(library.get("pendingTotal").asLong()).isEqualTo(1);

        expectJson(DrawerRequests.chooseBook(user, drawerSession, bookId), 200);
        JsonNode after = expectJson(DrawerRequests.library(user), 200);
        assertThat(pendingIds(after)).containsExactlyInAnyOrder(bookSession, drawerSession);
        assertThat(after.get("pendingTotal").asLong()).isEqualTo(2);
    }

    @Test
    @DisplayName("끝난 책 없는 세션은 기록(stats) sessionCount에 들지 않는다 / 대조: 끝난 책 세션은 든다 / 책을 골라도 스캔 세션이라 들지 않는다")
    void statsSkipBookLess() {
        TestUser user = signUp();
        String drawerSession = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, drawerSession, 1);
        clock().advance(Duration.ofMinutes(3));
        expectJson(DrawerRequests.end(user, drawerSession), 200);

        assertThat(expectJson(DrawerRequests.stats(user), 200)
                        .get("sessionCount")
                        .asInt())
                .isZero();

        String bookId = DrawerRequests.addBook(user, "기록에 남을 책");
        String bookSession = DrawerRequests.startWithBook(user, bookId);
        clock().advance(Duration.ofMinutes(10));
        expectJson(DrawerRequests.end(user, bookSession), 200);
        assertThat(expectJson(DrawerRequests.stats(user), 200)
                        .get("sessionCount")
                        .asInt())
                .isEqualTo(1);

        expectJson(DrawerRequests.chooseBook(user, drawerSession, bookId), 200);
        assertThat(expectJson(DrawerRequests.stats(user), 200)
                        .get("sessionCount")
                        .asInt())
                .isEqualTo(1);
    }

    @Test
    @DisplayName("끝난 책 없는 세션의 결산 GET /sessions/{id}/summary → 200, photoCount 2·savedCount 0")
    void summaryWorksWithoutBook() {
        TestUser user = signUp();
        String sessionId = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, sessionId, 1);
        DrawerRequests.registerPhoto(user, sessionId, 2);
        expectJson(DrawerRequests.end(user, sessionId), 200);

        JsonNode summary = expectJson(DrawerRequests.summary(user, sessionId), 200);

        assertThat(summary.get("photoCount").asInt()).isEqualTo(2);
        assertThat(summary.get("savedCount").asInt()).isZero();
    }

    @Test
    @DisplayName("책을 고른 서랍 세션은 스캔 세션이라 그 책 상세 sessions에 들지 않고 sessionTotal 0 / 대조: 같은 책의 읽기 세션은 든다")
    void bookDetailAfterChoosing() {
        TestUser user = signUp();
        String bookId = DrawerRequests.addBook(user, "상세 볼 책");
        String sessionId = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, sessionId, 1);
        expectJson(DrawerRequests.end(user, sessionId), 200);
        assertThat(expectJson(DrawerRequests.book(user, bookId), 200)
                        .get("sessionTotal")
                        .asInt())
                .isZero();

        expectJson(DrawerRequests.chooseBook(user, sessionId, bookId), 200);
        String reading = DrawerRequests.startWithBook(user, bookId);
        expectJson(DrawerRequests.end(user, reading), 200);

        JsonNode book = expectJson(DrawerRequests.book(user, bookId), 200);
        assertThat(book.get("sessionTotal").asInt()).isEqualTo(1);
        assertThat(book.get("sessions")).hasSize(1);
        assertThat(book.get("sessions").get(0).get("id").asString()).isEqualTo(reading);
    }

    private static List<String> pendingIds(JsonNode library) {
        List<String> ids = new ArrayList<>();
        library.get("pending").forEach(p -> ids.add(p.get("sessionId").asString()));
        return ids;
    }
}
