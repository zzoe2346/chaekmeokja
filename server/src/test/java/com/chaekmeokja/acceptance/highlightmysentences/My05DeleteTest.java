package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.itemIds;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.list;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.search;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.book;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.books;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.byId;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.delete;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.ids;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.library;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.similar;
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
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-05 문장을 지운다(D17).
 * 지운 문장은 목록·검색·상세·연관·문장 수·{@code recentHighlights}에서 빠지고, 다시 지워도 {@code 204}다.
 */
class My05DeleteTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-05 V42 DELETE → 204, 목록·검색·상세(404)·다른 문장의 similar·highlightCount·recentHighlights에서 빠짐 / 다시 DELETE → 204, deleted_at 그대로")
    void deletedSentenceDisappearsEverywhere() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05DeleteRows deleteRows = new My05DeleteRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "지우는 책");
        Completed c = MySentenceSetup.complete(
                user,
                worker,
                bookId,
                Page.of("지울 문장에는 고래가 산다", "남길 문장에는 바다가 있다").highlighted());
        String gone = rows.confirmed(c.sessionId(), "지울 문장에는 고래가 산다");
        String kept = rows.confirmed(c.sessionId(), "남길 문장에는 바다가 있다");
        // 코사인 1/√2 ≈ 0.71: 기준(0.5) 위라 지우기 전에는 서로 연관 있는 문장이다
        deleteRows.embed(gone, 1.0, 0.0);
        deleteRows.embed(kept, 1.0, 1.0);

        // 대조: 지우기 전에는 모두에 보인다
        assertThat(itemIds(expectJson(list(user), 200))).containsExactlyInAnyOrder(gone, kept);
        assertThat(itemIds(expectJson(search(user, "고래"), 200))).containsExactly(gone);
        expectJson(detail(user, gone), 200);
        assertThat(ids(expectJson(similar(user, kept), 200).get("items"))).containsExactly(gone);
        assertThat(byId(expectJson(books(user), 200).get("items"), bookId)
                        .get("highlightCount")
                        .asInt())
                .isEqualTo(2);
        JsonNode bookBefore = expectJson(book(user, bookId), 200);
        assertThat(bookBefore.get("highlightCount").asInt()).isEqualTo(2);
        assertThat(byId(bookBefore.get("sessions"), c.sessionId())
                        .get("highlightCount")
                        .asInt())
                .isEqualTo(2);
        JsonNode libraryBefore = expectJson(library(user), 200);
        assertThat(byId(libraryBefore.get("readingBooks"), bookId)
                        .get("highlightCount")
                        .asInt())
                .isEqualTo(2);
        assertThat(ids(libraryBefore.get("recentHighlights"))).containsExactlyInAnyOrder(gone, kept);

        Instant deletedAt = clock().now();
        delete(user, gone).expectStatus().isEqualTo(204);
        assertThat(deleteRows.deletedAt(gone)).isEqualTo(deletedAt);
        assertThat(deleteRows.deletedAt(kept)).isNull();

        assertThat(itemIds(expectJson(list(user), 200))).containsExactly(kept);
        assertThat(itemIds(expectJson(search(user, "고래"), 200))).isEmpty();
        expectError(detail(user, gone), 404, "NOT_FOUND");
        expectJson(detail(user, kept), 200);
        assertThat(ids(expectJson(similar(user, kept), 200).get("items"))).isEmpty();
        assertThat(byId(expectJson(books(user), 200).get("items"), bookId)
                        .get("highlightCount")
                        .asInt())
                .isEqualTo(1);
        JsonNode bookAfter = expectJson(book(user, bookId), 200);
        assertThat(bookAfter.get("highlightCount").asInt()).isEqualTo(1);
        assertThat(byId(bookAfter.get("sessions"), c.sessionId())
                        .get("highlightCount")
                        .asInt())
                .isEqualTo(1);
        JsonNode libraryAfter = expectJson(library(user), 200);
        assertThat(byId(libraryAfter.get("readingBooks"), bookId)
                        .get("highlightCount")
                        .asInt())
                .isEqualTo(1);
        assertThat(ids(libraryAfter.get("recentHighlights"))).containsExactly(kept);

        clock().advance(Duration.ofMinutes(5));
        delete(user, gone).expectStatus().isEqualTo(204);
        assertThat(deleteRows.deletedAt(gone)).isEqualTo(deletedAt);
    }

    @Test
    @DisplayName(
            "MY-05 V43 남의 문장 DELETE → 404, 그 문장 deleted_at null 그대로 / dismissed 문장 DELETE → 404, deleted_at null / 없는 ID → 404")
    void cannotDeleteOthersDismissedOrMissing() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05DeleteRows deleteRows = new My05DeleteRows(dataSource);
        TestUser owner = signUp();
        TestUser stranger = signUp();
        String bookId = MySentenceSetup.addBook(owner, "주인의 책");
        Completed c = MySentenceSetup.complete(
                owner,
                worker,
                bookId,
                Page.of("주인이 남긴 문장", "주인이 지울 문장").highlighted().withDismissed("고르지 않은 문장"));
        String ownersSentence = rows.confirmed(c.sessionId(), "주인이 남긴 문장");
        String ownersOther = rows.confirmed(c.sessionId(), "주인이 지울 문장");
        String dismissed = rows.id(c.sessionId(), "dismissed", "고르지 않은 문장");

        expectError(delete(stranger, ownersSentence), 404, "NOT_FOUND");
        assertThat(deleteRows.deletedAt(ownersSentence)).isNull();
        expectJson(detail(owner, ownersSentence), 200);

        expectError(delete(owner, dismissed), 404, "NOT_FOUND");
        assertThat(deleteRows.deletedAt(dismissed)).isNull();

        expectError(delete(owner, "hl_doesnotexist00000000"), 404, "NOT_FOUND");

        // 대조: 주인이 자기 confirmed 문장을 지우면 204
        delete(owner, ownersOther).expectStatus().isEqualTo(204);
        assertThat(deleteRows.deletedAt(ownersOther)).isEqualTo(clock().now());
    }
}
