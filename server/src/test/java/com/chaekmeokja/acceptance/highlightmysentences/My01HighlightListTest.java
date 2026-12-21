package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.itemIds;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.itemTexts;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.list;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-01 남긴 문장을 모아 본다: 최근 남긴 순, 문장·책 제목·쪽수, 책으로 거르기, 지운 문장·{@code dismissed} 빼기.
 */
class My01HighlightListTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-01 V1 문장 3개를 다른 시각에 남김 → 200, 최근 순, 항목 칸 id(hl_)·text·sentenceCount·book.id·book.title·page·markType·savedAt")
    void listsRecentFirstWithFields() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "모아 보는 책");

        Instant first = clock().now();
        Completed c1 = MySentenceSetup.complete(
                user, worker, bookId, Page.of("처음 남긴 문장").highlighted());
        clock().advance(Duration.ofMinutes(10));
        Instant second = clock().now();
        Completed c2 = MySentenceSetup.complete(
                user, worker, bookId, Page.of("두 번째 남긴 문장").highlighted());
        clock().advance(Duration.ofMinutes(10));
        Instant third = clock().now();
        Completed c3 = MySentenceSetup.complete(
                user, worker, bookId, Page.of("마지막 남긴 문장").highlighted());

        String id1 = rows.confirmed(c1.sessionId(), "처음 남긴 문장");
        String id2 = rows.confirmed(c2.sessionId(), "두 번째 남긴 문장");
        String id3 = rows.confirmed(c3.sessionId(), "마지막 남긴 문장");

        JsonNode body = expectJson(list(user), 200);
        assertThat(itemIds(body)).containsExactly(id3, id2, id1);
        assertThat(itemTexts(body)).containsExactly("마지막 남긴 문장", "두 번째 남긴 문장", "처음 남긴 문장");

        JsonNode latest = body.get("items").get(0);
        assertThat(latest.get("id").asString()).startsWith("hl_");
        assertThat(latest.get("sentenceCount").asInt()).isEqualTo(1);
        assertThat(latest.get("book").get("id").asString()).isEqualTo(bookId);
        assertThat(latest.get("book").get("title").asString()).isEqualTo("모아 보는 책");
        assertThat(latest.get("page").asInt()).isEqualTo(158);
        assertThat(latest.get("markType").asString()).isEqualTo("highlighter");

        assertThat(Instant.parse(body.get("items").get(0).get("savedAt").asString()))
                .isEqualTo(third);
        assertThat(Instant.parse(body.get("items").get(1).get("savedAt").asString()))
                .isEqualTo(second);
        assertThat(Instant.parse(body.get("items").get(2).get("savedAt").asString()))
                .isEqualTo(first);
    }

    @Test
    @DisplayName("MY-01 V2 고친 문장 → text가 고친 글")
    void showsEditedText() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "고쳐 둔 책");
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of("글짜가 틀린 문장", "고치지 않은 문장"));
        String edited = rows.confirmed(c.sessionId(), "글짜가 틀린 문장");
        String untouched = rows.confirmed(c.sessionId(), "고치지 않은 문장");
        rows.markEdited(edited, "글자가 맞는 문장");

        JsonNode body = expectJson(list(user), 200);
        Map<String, String> textById = new HashMap<>();
        body.get("items")
                .forEach(item ->
                        textById.put(item.get("id").asString(), item.get("text").asString()));
        assertThat(textById).containsOnlyKeys(edited, untouched);
        assertThat(textById.get(edited)).isEqualTo("글자가 맞는 문장");
        // 대조: 고치지 않은 문장은 원문 그대로
        assertThat(textById.get(untouched)).isEqualTo("고치지 않은 문장");
    }

    @Test
    @DisplayName("MY-01 V3 bookId=A책 → A책 문장만 / 남의 책 ID → 404 NOT_FOUND / 없는 책 ID → 404")
    void filtersByBook() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        TestUser other = signUp();
        String bookA = MySentenceSetup.addBook(user, "걸러 볼 A책");
        String bookB = MySentenceSetup.addBook(user, "걸러 볼 B책");
        String othersBook = MySentenceSetup.addBook(other, "남의 책");

        Completed a = MySentenceSetup.complete(user, worker, bookA, Page.of("A책 첫 문장", "A책 둘째 문장"));
        clock().advance(Duration.ofMinutes(1));
        Completed b = MySentenceSetup.complete(user, worker, bookB, Page.of("B책 문장"));
        MySentenceSetup.complete(other, worker, othersBook, Page.of("남의 책 문장"));

        String a1 = rows.confirmed(a.sessionId(), "A책 첫 문장");
        String a2 = rows.confirmed(a.sessionId(), "A책 둘째 문장");
        String b1 = rows.confirmed(b.sessionId(), "B책 문장");

        JsonNode onlyA = expectJson(list(user, Map.of("bookId", bookA)), 200);
        assertThat(itemIds(onlyA)).containsExactlyInAnyOrder(a1, a2);
        assertThat(onlyA.get("items"))
                .allSatisfy(item ->
                        assertThat(item.get("book").get("id").asString()).isEqualTo(bookA));

        // 대조: bookId 없이는 두 책 모두
        assertThat(itemIds(expectJson(list(user), 200))).containsExactlyInAnyOrder(a1, a2, b1);

        expectError(list(user, Map.of("bookId", othersBook)), 404, "NOT_FOUND");
        expectError(list(user, Map.of("bookId", "bk_doesnotexist0000")), 404, "NOT_FOUND");
        // 대조: 남의 책은 그 주인에게는 보인다
        assertThat(itemTexts(expectJson(list(other, Map.of("bookId", othersBook)), 200)))
                .containsExactly("남의 책 문장");
    }

    @Test
    @DisplayName("MY-01 V4 confirmed 1개, dismissed 1개, 지운 문장 1개 → 목록에 confirmed 1개만")
    void hidesDismissedAndDeleted() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "골라 남긴 책");
        Completed c = MySentenceSetup.complete(
                user, worker, bookId, Page.of("남아 있는 문장", "지울 문장").withDismissed("고르지 않은 표시 문장"));
        String kept = rows.confirmed(c.sessionId(), "남아 있는 문장");
        String deleted = rows.confirmed(c.sessionId(), "지울 문장");
        String dismissed = rows.id(c.sessionId(), "dismissed", "고르지 않은 표시 문장");

        // 대조: 지우기 전에는 confirmed 둘이 보인다
        assertThat(itemIds(expectJson(list(user), 200)))
                .containsExactlyInAnyOrder(kept, deleted)
                .doesNotContain(dismissed);

        rows.markDeleted(deleted, clock().now());

        JsonNode body = expectJson(list(user), 200);
        assertThat(itemIds(body)).containsExactly(kept);
        assertThat(itemTexts(body)).containsExactly("남아 있는 문장");
    }

    @Test
    @DisplayName("MY-01 V5 사용자 A 문장 2개, B 문장 1개 → A의 목록 2개, B의 문장 없음")
    void listsOnlyMine() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser a = signUp();
        TestUser b = signUp();
        Completed ca = MySentenceSetup.complete(
                a, worker, MySentenceSetup.addBook(a, "같은 제목의 책"), Page.of("A의 첫 문장", "A의 둘째 문장"));
        Completed cb = MySentenceSetup.complete(b, worker, MySentenceSetup.addBook(b, "같은 제목의 책"), Page.of("B의 문장"));
        String a1 = rows.confirmed(ca.sessionId(), "A의 첫 문장");
        String a2 = rows.confirmed(ca.sessionId(), "A의 둘째 문장");
        String b1 = rows.confirmed(cb.sessionId(), "B의 문장");

        JsonNode ofA = expectJson(list(a), 200);
        assertThat(itemIds(ofA)).containsExactlyInAnyOrder(a1, a2).doesNotContain(b1);

        // 대조: B는 자기 문장 하나를 본다
        assertThat(itemIds(expectJson(list(b), 200))).containsExactly(b1);
    }

    @Test
    @DisplayName("MY-01 V7 쪽수 없는 사진의 문장 → page: null / 직접 입력 → markType: \"manual\"")
    void pageNullAndManual() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "쪽수 없는 책");
        Completed noPage = MySentenceSetup.complete(
                user, worker, bookId, Page.of("쪽수 없는 사진의 문장").withoutPageNumber());
        clock().advance(Duration.ofMinutes(1));
        Completed withPage = MySentenceSetup.complete(
                user, worker, bookId, Page.of("쪽수 있는 사진의 문장").withManual("직접 입력한 문장"));

        String noPageId = rows.confirmed(noPage.sessionId(), "쪽수 없는 사진의 문장");
        String pagedId = rows.confirmed(withPage.sessionId(), "쪽수 있는 사진의 문장");
        String manualId = rows.confirmed(withPage.sessionId(), "직접 입력한 문장");

        Map<String, JsonNode> byId = new HashMap<>();
        expectJson(list(user), 200)
                .get("items")
                .forEach(item -> byId.put(item.get("id").asString(), item));
        assertThat(byId).containsOnlyKeys(noPageId, pagedId, manualId);

        JsonNode noPageItem = byId.get(noPageId);
        assertThat(noPageItem.has("page")).isTrue();
        assertThat(noPageItem.get("page").isNull()).isTrue();
        // 대조: 쪽수 있는 사진은 그 쪽수
        assertThat(byId.get(pagedId).get("page").asInt()).isEqualTo(158);

        assertThat(byId.get(manualId).get("markType").asString()).isEqualTo("manual");
        assertThat(byId.get(manualId).get("text").asString()).isEqualTo("직접 입력한 문장");
        // 대조: 고른 문장(표시 없음)은 manual이 아니다
        assertThat(byId.get(pagedId).get("markType").asString()).isEqualTo("none");
    }
}
