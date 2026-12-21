package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.body;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.put;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 문장을 지우면({@code DELETE /highlights/{id}}, 소프트 삭제) 그 감상도 응답에 나오지 않는다: 상세는 404이고, 감상을 다시 쓰거나 지우는
 * PUT도 404다. 지우지 않은 옆 문장의 감상은 그대로 보인다.
 */
class FeelHighlightDeleteTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "FEEL V17 감상을 남긴 문장 DELETE → 204, GET → 404, PUT(저장·세 칸 빈 지우기) → 404 / 대조: 지우기 전 GET feeling 있음, 지우지 않은 옆 문장 GET feeling 그대로")
    void deletedSentenceHidesFeeling() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "감상째 지울 책"), Page.of("감상째 지울 문장", "감상을 남길 옆 문장"));
        String gone = rows.confirmed(c.sessionId(), "감상째 지울 문장");
        String kept = rows.confirmed(c.sessionId(), "감상을 남길 옆 문장");
        expectJson(save(user, gone, 2, List.of("reflection"), "지울 문장의 감상"), 200);
        expectJson(save(user, kept, 5, List.of("excitement"), "남을 문장의 감상"), 200);
        // 대조: 지우기 전에는 감상이 보인다
        assertThat(expectJson(detail(user, gone), 200)
                        .get("feeling")
                        .get("memo")
                        .asString())
                .isEqualTo("지울 문장의 감상");

        user.api()
                .delete()
                .uri("/highlights/{highlightId}", gone)
                .exchange()
                .expectStatus()
                .isEqualTo(204);

        expectError(detail(user, gone), 404, "NOT_FOUND");
        expectError(save(user, gone, 4, List.of("comfort"), "지운 뒤 쓴 감상"), 404, "NOT_FOUND");
        expectError(put(user, gone, body(null, List.of(), "")), 404, "NOT_FOUND");
        expectError(detail(user, gone), 404, "NOT_FOUND");

        JsonNode feeling = expectJson(detail(user, kept), 200).get("feeling");
        assertThat(feeling.get("rating").asInt()).isEqualTo(5);
        assertThat(emotions(feeling)).containsExactly("excitement");
        assertThat(feeling.get("memo").asString()).isEqualTo("남을 문장의 감상");
    }
}
