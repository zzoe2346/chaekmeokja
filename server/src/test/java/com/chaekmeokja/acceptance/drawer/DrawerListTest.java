package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 서랍 목록({@code GET /drawer}): 내 책 없는 세션 중 {@code done}이 아닌 것, 최근 순. 상한은 {@code drawer-limit}(50).
 */
class DrawerListTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "책 없는 세션 둘(사진 4장 reviewing, 사진 1장 open) → 최근 순 2줄, sessionId·capturedAt·photoCount, photoIds는 찍은 순서로 앞 3장")
    void itemsNewestFirstWithPreview() {
        TestUser user = signUp();
        String older = DrawerRequests.startWithoutBook(user);
        List<String> photos = new ArrayList<>();
        for (int shot = 1; shot <= 4; shot++) {
            photos.add(DrawerRequests.registerPhoto(user, older, shot));
        }
        Instant olderStarted = Instant.parse(expectJson(DrawerRequests.end(user, older), 200)
                .get("startedAt")
                .asString());
        clock().advance(Duration.ofMinutes(5));
        String newer = DrawerRequests.startWithoutBook(user);
        String newerPhoto = DrawerRequests.registerPhoto(user, newer, 1);

        JsonNode items = expectJson(DrawerRequests.drawer(user.api()), 200).get("items");

        assertThat(items).hasSize(2);
        JsonNode first = items.get(0);
        assertThat(first.get("sessionId").asString()).isEqualTo(newer);
        assertThat(first.get("photoCount").asInt()).isEqualTo(1);
        assertThat(ids(first.get("photoIds"))).containsExactly(newerPhoto);
        JsonNode second = items.get(1);
        assertThat(second.get("sessionId").asString()).isEqualTo(older);
        assertThat(Instant.parse(second.get("capturedAt").asString())).isEqualTo(olderStarted);
        assertThat(second.get("photoCount").asInt()).isEqualTo(4);
        assertThat(ids(second.get("photoIds"))).containsExactlyElementsOf(photos.subList(0, 3));
    }

    @Test
    @DisplayName("책 세션·사진 없이 끝난(done) 책 없는 세션·책을 고른 세션·남의 책 없는 세션은 빠진다 / 대조: 내 책 없는 세션은 보인다")
    void excludesOthers() {
        TestUser user = signUp();
        String kept = DrawerRequests.startWithoutBook(user);
        String bookId = DrawerRequests.addBook(user, "서랍 밖 책");
        DrawerRequests.startWithBook(user, bookId);
        String done = DrawerRequests.startWithoutBook(user);
        expectJson(DrawerRequests.end(user, done), 200);
        String chosen = DrawerRequests.startWithoutBook(user);
        expectJson(DrawerRequests.chooseBook(user, chosen, bookId), 200);
        TestUser stranger = signUp();
        DrawerRequests.startWithoutBook(stranger);

        JsonNode items = expectJson(DrawerRequests.drawer(user.api()), 200).get("items");

        List<String> sessionIds = new ArrayList<>();
        items.forEach(i -> sessionIds.add(i.get("sessionId").asString()));
        assertThat(sessionIds).containsExactly(kept);
        assertThat(expectJson(DrawerRequests.drawer(stranger.api()), 200).get("items"))
                .hasSize(1);
    }

    @Test
    @DisplayName("책 없는 세션 51개 → items 50줄(drawer-limit), 가장 오래된 하나가 빠진다")
    void capped() {
        TestUser user = signUp();
        String oldest = DrawerRequests.startWithoutBook(user);
        for (int i = 0; i < 50; i++) {
            clock().advance(Duration.ofSeconds(1));
            DrawerRequests.startWithoutBook(user);
        }

        JsonNode items = expectJson(DrawerRequests.drawer(user.api()), 200).get("items");

        assertThat(items).hasSize(50);
        List<String> sessionIds = new ArrayList<>();
        items.forEach(i -> sessionIds.add(i.get("sessionId").asString()));
        assertThat(sessionIds).doesNotContain(oldest);
    }

    @Test
    @DisplayName("서랍이 비었으면 → 200 items [] / 토큰 없음 → 401")
    void emptyAndLoginRequired() {
        assertThat(expectJson(DrawerRequests.drawer(signUp().api()), 200).get("items"))
                .isEmpty();
        expectLoginRequired(api(), DrawerRequests::drawer);
    }

    private static List<String> ids(JsonNode array) {
        List<String> ids = new ArrayList<>();
        array.forEach(n -> ids.add(n.asString()));
        return ids;
    }
}
