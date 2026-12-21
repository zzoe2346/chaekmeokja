package com.chaekmeokja.acceptance.booklibrary;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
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
 * LIB-01 사용자는 서재에서 읽고 있는 책과 다 읽은 책 수를 본다. {@code GET /library}.
 */
class Lib01LibraryTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "LIB-01 책이 없으면 → readingBooks [], readingBookTotal 0, finishedBookCount 0, 다른 기능 칸은 null·[]·0이고 키는 모두 있다")
    void emptyLibrary() {
        JsonNode library = library(signUp());

        assertThat(library.properties().stream().map(e -> e.getKey()).toList())
                .containsExactlyInAnyOrder(
                        "openSession",
                        "pending",
                        "pendingTotal",
                        "readingBooks",
                        "readingBookTotal",
                        "finishedBookCount",
                        "todayReview",
                        "recentHighlights");
        assertThat(library.get("openSession").isNull()).isTrue();
        assertThat(library.get("pending").isArray()).isTrue();
        assertThat(library.get("pending")).isEmpty();
        assertThat(library.get("pendingTotal").asInt()).isZero();
        assertThat(library.get("readingBooks").isArray()).isTrue();
        assertThat(library.get("readingBooks")).isEmpty();
        assertThat(library.get("readingBookTotal").asInt()).isZero();
        assertThat(library.get("finishedBookCount").asInt()).isZero();
        assertThat(library.get("todayReview").isNull()).isTrue();
        assertThat(library.get("recentHighlights").isArray()).isTrue();
        assertThat(library.get("recentHighlights")).isEmpty();
    }

    @Test
    @DisplayName("LIB-01 읽는 책이 21권이면 → readingBooks 20권(GET /books?status=reading 첫 20권과 같은 순서), readingBookTotal 21")
    void readingBooksCapped() {
        TestUser user = signUp();
        for (int i = 0; i < 21; i++) {
            BookRequests.addId(user, "서재 " + i, null);
            clock().advance(Duration.ofMinutes(1));
        }

        JsonNode library = library(user);

        assertThat(library.get("readingBooks")).hasSize(20);
        assertThat(library.get("readingBookTotal").asInt()).isEqualTo(21);
        JsonNode firstPage = expectJson(BookRequests.list(user, "status=reading&limit=20"), 200);
        assertThat(ids(library.get("readingBooks"))).containsExactlyElementsOf(ids(firstPage.get("items")));
    }

    @Test
    @DisplayName("LIB-01 서재의 책은 책 한 권의 모양(GET /books/{id}와 같은 칸)이다")
    void bookShape() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "서재 모양", "저자");

        JsonNode book = library(user).get("readingBooks").get(0);

        JsonNode detail = expectJson(BookRequests.get(user, bookId), 200);
        for (String field : List.of("id", "title", "author", "status", "highlightCount", "lastReadAt", "createdAt")) {
            assertThat(book.get(field)).as(field).isEqualTo(detail.get(field));
        }
    }

    @Test
    @DisplayName("LIB-01 다 읽은 책은 → readingBooks에 없고 readingBookTotal에 세지 않으며 finishedBookCount에 센다")
    void finishedBooksCounted() {
        TestUser user = signUp();
        String reading = BookRequests.addId(user, "읽는 중", null);
        BookRequests.finish(user, BookRequests.addId(user, "다 읽음 1", null));
        BookRequests.finish(user, BookRequests.addId(user, "다 읽음 2", null));

        JsonNode library = library(user);

        assertThat(ids(library.get("readingBooks"))).containsExactly(reading);
        assertThat(library.get("readingBookTotal").asInt()).isEqualTo(1);
        assertThat(library.get("finishedBookCount").asInt()).isEqualTo(2);
    }

    @Test
    @DisplayName("LIB-01 다른 사용자의 책은 서재에도 수에도 없다")
    void otherUsersBooksHidden() {
        TestUser owner = signUp();
        BookRequests.addId(owner, "남의 읽는 책", null);
        BookRequests.finish(owner, BookRequests.addId(owner, "남의 다 읽은 책", null));

        JsonNode library = library(signUp());

        assertThat(library.get("readingBooks")).isEmpty();
        assertThat(library.get("readingBookTotal").asInt()).isZero();
        assertThat(library.get("finishedBookCount").asInt()).isZero();
    }

    @Test
    @DisplayName("LIB-01 로그인하지 않으면 → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(api(), c -> c.get().uri("/library").exchange());
    }

    private static JsonNode library(TestUser user) {
        return expectJson(user.api().get().uri("/library").exchange(), 200);
    }

    private static List<String> ids(JsonNode books) {
        List<String> ids = new ArrayList<>();
        books.forEach(book -> ids.add(book.get("id").asString()));
        return ids;
    }
}
