package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.itemIds;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.list;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.nextCursor;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-01 목록의 커서 페이지네이션({@code common.pagination.PageRequest}). 45개는 한 번의 완료로 남겨 {@code created_at}이 모두 같으므로 순서는
 * {@code id} 내림차순이다.
 */
class My01HighlightPagingTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-01 V6 문장 45개 limit=20 → 20·20·5, 마지막 nextCursor: null, 겹침·빠짐 없음 / limit=50 → 45개 / limit=51·limit=0 → 422 VALIDATION_FAILED / 잘못된 cursor → 400")
    void pagesWithCursor() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "마흔다섯 문장의 책");
        List<String> texts = new ArrayList<>();
        for (int n = 1; n <= 45; n++) {
            texts.add("넘겨 볼 " + n + "번째 문장입니다.");
        }
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of(texts));
        List<String> expected = texts.stream()
                .map(t -> rows.confirmed(c.sessionId(), t))
                .sorted(Comparator.comparingLong(rows::internalId).reversed())
                .toList();

        JsonNode page1 = expectJson(list(user, Map.of("limit", "20")), 200);
        assertThat(itemIds(page1)).hasSize(20);
        assertThat(nextCursor(page1)).isNotNull();
        JsonNode page2 = expectJson(list(user, Map.of("limit", "20", "cursor", nextCursor(page1))), 200);
        assertThat(itemIds(page2)).hasSize(20);
        assertThat(nextCursor(page2)).isNotNull();
        JsonNode page3 = expectJson(list(user, Map.of("limit", "20", "cursor", nextCursor(page2))), 200);
        assertThat(itemIds(page3)).hasSize(5);
        assertThat(nextCursor(page3)).isNull();

        List<String> all = new ArrayList<>();
        all.addAll(itemIds(page1));
        all.addAll(itemIds(page2));
        all.addAll(itemIds(page3));
        assertThat(all).containsExactlyElementsOf(expected);

        JsonNode fifty = expectJson(list(user, Map.of("limit", "50")), 200);
        assertThat(itemIds(fifty)).containsExactlyElementsOf(expected);
        assertThat(nextCursor(fifty)).isNull();

        expectError(list(user, Map.of("limit", "51")), 422, "VALIDATION_FAILED");
        expectError(list(user, Map.of("limit", "0")), 422, "VALIDATION_FAILED");
        expectError(list(user, Map.of("cursor", "not-a-cursor-we-gave")), 400, "BAD_REQUEST");
    }
}
