package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 서재와 책에 채우는 문장 칸(LIB-01·04):
 * {@code GET /library}의 {@code recentHighlights}·{@code readingBooks[].highlightCount}, {@code GET /books} 항목과
 * {@code GET /books/{id}}의 {@code highlightCount}, 책 상세 {@code sessions[].highlightCount}. 세는 것은
 * {@code confirmed}이고 지우지 않은 문장뿐이다. 문장 지우기 API는 다음 단위라 지운 문장은 {@link MySentenceRows#markDeleted}로 만든다.
 */
class Lib01HighlightCountsTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("LIB-01 V58 문장 7개(하나는 지움, 하나는 dismissed) → recentHighlights가 남은 것 중 최근 2개 { id, text }(SEO-256)")
    void recentHighlightsSkipDeletedAndDismissed() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "최근 문장을 보는 책");

        // 세션마다 1분씩 띄워 남긴다. 지울 문장과 dismissed 문장은 가장 나중이라, 빼지 않으면 맨 앞에 온다
        List<String> kept = new ArrayList<>();
        for (int i = 1; i <= 5; i++) {
            String text = "남은 문장 " + i;
            Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of(text));
            kept.add(rows.confirmed(c.sessionId(), text));
            clock().advance(Duration.ofMinutes(1));
        }
        Completed last =
                MySentenceSetup.complete(user, worker, bookId, Page.of("지울 문장").withDismissed("고르지 않은 표시 문장"));
        String deleted = rows.confirmed(last.sessionId(), "지울 문장");
        String dismissed = rows.id(last.sessionId(), "dismissed", "고르지 않은 표시 문장");
        rows.markDeleted(deleted, clock().now());

        JsonNode recent = library(user).get("recentHighlights");

        assertThat(recent.isArray()).isTrue();
        assertThat(ids(recent)).containsExactly(kept.get(4), kept.get(3)).doesNotContain(deleted, dismissed);
        List<String> texts = new ArrayList<>();
        recent.forEach(item -> texts.add(item.get("text").asString()));
        assertThat(texts).containsExactly("남은 문장 5", "남은 문장 4");
        for (JsonNode item : recent) {
            assertThat(item.propertyNames()).containsExactlyInAnyOrder("id", "text", "bookTitle", "page");
        }
    }

    @Test
    @DisplayName(
            "LIB-01 QA10-09 A책 158쪽 문장, B책 쪽수 없는 문장 → recentHighlights 줄마다 bookTitle과 page(B는 null). 대조군: 두 줄의 bookTitle이 서로 다름")
    void recentHighlightsCarryBookTitleAndPage() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookA = MySentenceSetup.addBook(user, "쪽이 있는 A책");
        String bookB = MySentenceSetup.addBook(user, "쪽이 없는 B책");

        Completed first = MySentenceSetup.complete(user, worker, bookA, Page.of("A책 문장"));
        String withPage = rows.confirmed(first.sessionId(), "A책 문장");
        clock().advance(Duration.ofMinutes(1));
        Completed second =
                MySentenceSetup.complete(user, worker, bookB, Page.of("B책 문장").withoutPageNumber());
        String withoutPage = rows.confirmed(second.sessionId(), "B책 문장");

        Map<String, JsonNode> recent = byId(library(user).get("recentHighlights"));

        assertThat(recent.get(withPage).get("bookTitle").asString()).isEqualTo("쪽이 있는 A책");
        assertThat(recent.get(withPage).get("page").asInt()).isEqualTo(MySentenceSetup.PAGE);
        assertThat(recent.get(withoutPage).get("bookTitle").asString()).isEqualTo("쪽이 없는 B책");
        assertThat(recent.get(withoutPage).get("page").isNull()).isTrue();
    }

    @Test
    @DisplayName(
            "LIB-04 V59 A책 confirmed 3(그중 1개 지움)·dismissed 1, B책 0 → GET /books·서재 readingBooks·책 상세의 A highlightCount 2, B 0, 책 상세 세션 줄도 세션별로 같은 규칙")
    void highlightCountsSkipDeletedAndDismissed() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookA = MySentenceSetup.addBook(user, "문장을 세는 A책");
        String bookB = MySentenceSetup.addBook(user, "문장 없는 B책");

        // 세션1: confirmed 2 + dismissed 1 → 2. 세션2: confirmed 1을 지움 → 0. A책 합 2
        Completed first = MySentenceSetup.complete(
                user, worker, bookA, Page.of("A책 첫 문장", "A책 둘째 문장").withDismissed("A책 고르지 않은 문장"));
        clock().advance(Duration.ofMinutes(1));
        Completed second = MySentenceSetup.complete(user, worker, bookA, Page.of("A책 지울 문장"));
        rows.markDeleted(rows.confirmed(second.sessionId(), "A책 지울 문장"), clock().now());

        // GET /books 항목
        Map<String, JsonNode> listed =
                byId(expectJson(user.api().get().uri("/books").exchange(), 200).get("items"));
        assertThat(listed).containsKeys(bookA, bookB);
        assertThat(listed.get(bookA).get("highlightCount").asInt()).isEqualTo(2);
        assertThat(listed.get(bookB).get("highlightCount").asInt()).isEqualTo(0);

        // 서재 readingBooks
        Map<String, JsonNode> reading = byId(library(user).get("readingBooks"));
        assertThat(reading).containsKeys(bookA, bookB);
        assertThat(reading.get(bookA).get("highlightCount").asInt()).isEqualTo(2);
        assertThat(reading.get(bookB).get("highlightCount").asInt()).isEqualTo(0);

        // 책 상세
        JsonNode detailA = book(user, bookA);
        assertThat(detailA.get("highlightCount").asInt()).isEqualTo(2);
        assertThat(book(user, bookB).get("highlightCount").asInt()).isEqualTo(0);

        // 책 상세 세션 줄
        Map<String, JsonNode> sessions = byId(detailA.get("sessions"));
        assertThat(sessions).containsOnlyKeys(first.sessionId(), second.sessionId());
        assertThat(sessions.get(first.sessionId()).get("highlightCount").asInt())
                .isEqualTo(2);
        assertThat(sessions.get(second.sessionId()).get("highlightCount").asInt())
                .isEqualTo(0);
    }

    private static JsonNode library(TestUser user) {
        return expectJson(user.api().get().uri("/library").exchange(), 200);
    }

    private static JsonNode book(TestUser user, String bookId) {
        return expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
    }

    private static List<String> ids(JsonNode items) {
        List<String> ids = new ArrayList<>();
        items.forEach(item -> ids.add(item.get("id").asString()));
        return ids;
    }

    private static Map<String, JsonNode> byId(JsonNode items) {
        Map<String, JsonNode> byId = new HashMap<>();
        items.forEach(item -> byId.put(item.get("id").asString(), item));
        return byId;
    }
}
