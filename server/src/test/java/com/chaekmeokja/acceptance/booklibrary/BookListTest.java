package com.chaekmeokja.acceptance.booklibrary;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import tools.jackson.databind.JsonNode;

/**
 * 사용자는 책 목록을 넘겨 본다. {@code GET /books?status=&cursor=&limit=}와 커서 페이지네이션.
 */
class BookListTest extends AcceptanceTest {

    @Test
    @DisplayName("LIB-01 책 45권을 limit=20으로 넘기면 → 20·20·5권, 마지막 nextCursor null, 추가한 시각 내림차순으로 겹침·빠짐 없음")
    void pagesThroughBooks() {
        TestUser user = signUp();
        List<String> added = new ArrayList<>();
        for (int i = 0; i < 45; i++) {
            added.add(BookRequests.addId(user, "책 " + i, null));
            clock().advance(Duration.ofMinutes(1));
        }
        List<String> expected = new ArrayList<>(added);
        Collections.reverse(expected); // 늦게 추가한 책이 먼저

        List<String> seen = new ArrayList<>();
        List<Integer> sizes = new ArrayList<>();
        String cursor = null;
        do {
            JsonNode page = expectJson(
                    BookRequests.list(user, "limit=20" + (cursor == null ? "" : "&cursor=" + encode(cursor))), 200);
            sizes.add(page.get("items").size());
            page.get("items").forEach(book -> seen.add(book.get("id").asString()));
            assertThat(page.has("nextCursor")).isTrue();
            cursor = page.get("nextCursor").isNull()
                    ? null
                    : page.get("nextCursor").asString();
        } while (cursor != null && sizes.size() < 10);

        assertThat(sizes).containsExactly(20, 20, 5);
        assertThat(seen).containsExactlyElementsOf(expected);
    }

    @Test
    @DisplayName("LIB-01 목록의 책은 책 한 권의 모양(GET /books/{id}와 같은 칸)이다")
    void itemShape() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "모양 볼 책", "저자");

        JsonNode item =
                expectJson(BookRequests.list(user, ""), 200).get("items").get(0);

        JsonNode detail = expectJson(BookRequests.get(user, bookId), 200);
        for (String field : List.of("id", "title", "author", "status", "highlightCount", "lastReadAt", "createdAt")) {
            assertThat(item.get(field)).as(field).isEqualTo(detail.get(field));
        }
    }

    @Test
    @DisplayName("LIB-01 같은 시각에 추가한 책은 → id 내림차순, 페이지 경계에서도 겹침·빠짐 없음")
    void sameTimeOrderedById() {
        TestUser user = signUp();
        List<String> added = new ArrayList<>();
        for (int i = 0; i < 5; i++) {
            added.add(BookRequests.addId(user, "같은 시각 " + i, null));
        }
        List<String> expected =
                added.stream().sorted(Collections.reverseOrder()).toList();

        JsonNode first = expectJson(BookRequests.list(user, "limit=2"), 200);
        JsonNode second = expectJson(
                BookRequests.list(
                        user, "limit=2&cursor=" + encode(first.get("nextCursor").asString())),
                200);
        JsonNode third = expectJson(
                BookRequests.list(
                        user,
                        "limit=2&cursor=" + encode(second.get("nextCursor").asString())),
                200);

        List<String> seen = new ArrayList<>();
        for (JsonNode page : List.of(first, second, third)) {
            page.get("items").forEach(book -> seen.add(book.get("id").asString()));
        }
        assertThat(seen).containsExactlyElementsOf(expected);
        assertThat(third.get("nextCursor").isNull()).isTrue();
    }

    @Test
    @DisplayName("LIB-01 status=finished면 다 읽은 책만, status=reading이면 읽는 책만, 없으면 둘 다")
    void filtersByStatus() {
        TestUser user = signUp();
        String reading = BookRequests.addId(user, "읽는 책", null);
        clock().advance(Duration.ofMinutes(1));
        String finished = BookRequests.addId(user, "다 읽은 책", null);
        BookRequests.finish(user, finished);

        assertThat(ids(expectJson(BookRequests.list(user, "status=finished"), 200)))
                .containsExactly(finished);
        assertThat(ids(expectJson(BookRequests.list(user, "status=reading"), 200)))
                .containsExactly(reading);
        assertThat(ids(expectJson(BookRequests.list(user, ""), 200))).containsExactly(finished, reading);
        assertThat(expectJson(BookRequests.list(user, "status=finished"), 200)
                        .get("items")
                        .get(0)
                        .get("status")
                        .asString())
                .isEqualTo("finished");
    }

    @Test
    @DisplayName("LIB-01 status가 reading·finished가 아니면(done) → 422 VALIDATION_FAILED")
    void unknownStatus() {
        expectError(BookRequests.list(signUp(), "status=done"), 422, "VALIDATION_FAILED");
    }

    @ParameterizedTest
    @ValueSource(strings = {"0", "51", "abc", "-1"})
    @DisplayName("페이지네이션 limit이 1~50 밖이거나 숫자가 아니면 → 422 VALIDATION_FAILED")
    void limitOutOfRange(String limit) {
        expectError(BookRequests.list(signUp(), "limit=" + limit), 422, "VALIDATION_FAILED");
    }

    @Test
    @DisplayName("페이지네이션 limit=50은 → 50권, 없으면 → 20권")
    void limitBoundaries() {
        TestUser user = signUp();
        for (int i = 0; i < 51; i++) {
            BookRequests.addId(user, "한도 " + i, null);
        }

        JsonNode fifty = expectJson(BookRequests.list(user, "limit=50"), 200);
        JsonNode byDefault = expectJson(BookRequests.list(user, ""), 200);

        assertThat(fifty.get("items")).hasSize(50);
        assertThat(fifty.get("nextCursor").isNull()).isFalse();
        assertThat(byDefault.get("items")).hasSize(20);
    }

    @ParameterizedTest
    @ValueSource(strings = {"not-a-cursor", "%%%", "eyJ4IjoxfQ", "AAAA", "YWJjCmJrX3g"})
    @DisplayName("페이지네이션 풀 수 없는 커서(정렬 값이 시각이 아닌 것 포함)면 → 400 BAD_REQUEST")
    void brokenCursor(String cursor) {
        TestUser user = signUp();
        BookRequests.addId(user, "커서 확인", null);

        expectError(BookRequests.list(user, "cursor=" + encode(cursor)), 400, "BAD_REQUEST");
    }

    @Test
    @DisplayName("LIB-01 다른 사용자의 책은 목록에 없다")
    void otherUsersBooksHidden() {
        TestUser owner = signUp();
        TestUser other = signUp();
        BookRequests.addId(owner, "남의 책", null);
        String mine = BookRequests.addId(other, "내 책", null);

        assertThat(ids(expectJson(BookRequests.list(other, ""), 200))).containsExactly(mine);
    }

    @Test
    @DisplayName("LIB-01 책이 없으면 → items [], nextCursor null")
    void empty() {
        JsonNode page = expectJson(BookRequests.list(signUp(), ""), 200);

        assertThat(page.get("items")).isEmpty();
        assertThat(page.has("nextCursor")).isTrue();
        assertThat(page.get("nextCursor").isNull()).isTrue();
    }

    @Test
    @DisplayName("LIB-01 로그인하지 않으면 → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(api(), c -> c.get().uri("/books").exchange());
    }

    private static List<String> ids(JsonNode page) {
        List<String> ids = new ArrayList<>();
        page.get("items").forEach(book -> ids.add(book.get("id").asString()));
        return ids;
    }

    private static String encode(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
