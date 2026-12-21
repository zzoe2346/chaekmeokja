package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 감상의 가장자리: PostgreSQL {@code text}에 넣을 수 없는 NUL 문자가 든 감상은 500이 아니라 422로 막고, 감상 저장과 문장 지우기가 겹쳐도
 * 지운 문장에 뒤늦게 감상 행이 생기지 않는다.
 */
class FeelEdgeTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "FEEL V20 memo에 NUL 문자(\\u0000)가 든 PUT → 422 VALIDATION_FAILED, details.fields.memo, 있던 감상 그대로(500 아님) / 대조: 같은 문장에 NUL 없는 memo → 200")
    void nulInMemoIsRejected() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "NUL을 보낼 책"), Page.of("NUL이 든 감상을 받을 문장"));
        String id = rows.confirmed(c.sessionId(), "NUL이 든 감상을 받을 문장");
        expectJson(save(user, id, 3, List.of("insight"), "그대로 남을 감상"), 200);

        JsonNode error = expectError(save(user, id, 4, List.of("comfort"), "앞\u0000뒤"), 422, "VALIDATION_FAILED");
        assertThat(error.path("details").path("fields").path("memo").asString()).isNotBlank();
        JsonNode kept = expectJson(detail(user, id), 200).get("feeling");
        assertThat(kept.get("rating").asInt()).isEqualTo(3);
        assertThat(emotions(kept)).containsExactly("insight");
        assertThat(kept.get("memo").asString()).isEqualTo("그대로 남을 감상");

        // 대조: NUL을 뺀 같은 글은 저장된다
        JsonNode saved =
                expectJson(save(user, id, 4, List.of("comfort"), "앞뒤"), 200).get("feeling");
        assertThat(saved.get("memo").asString()).isEqualTo("앞뒤");
    }

    @Test
    @DisplayName(
            "FEEL V21 같은 문장에 감상 PUT과 DELETE /highlights/{id}를 동시에 × 문장 6개 → PUT은 200 또는 404뿐, DELETE는 204, 끝난 뒤 GET 404, PUT이 404를 받은 문장은 highlight_feelings 행 0")
    void putRacingDeleteLeavesNoFeelingOnRejectedPut() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        List<String> texts = List.of(
                "지우기와 겹칠 첫 문장", "지우기와 겹칠 둘째 문장", "지우기와 겹칠 셋째 문장", "지우기와 겹칠 넷째 문장", "지우기와 겹칠 다섯째 문장", "지우기와 겹칠 여섯째 문장");
        Completed c =
                MySentenceSetup.complete(user, worker, MySentenceSetup.addBook(user, "지우기와 겹칠 책"), Page.of(texts));

        for (String text : texts) {
            String id = rows.confirmed(c.sessionId(), text);

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(save(user, id, 4, List.of("resolve"), "지우기와 겹친 감상"))
                            : ApiResponse.of(user.api()
                                    .delete()
                                    .uri("/highlights/{highlightId}", id)
                                    .exchange()));
            int putStatus = responses.get(0).status();
            int deleteStatus = responses.get(1).status();

            assertThat(putStatus).as(text + " PUT").isIn(200, 404);
            assertThat(deleteStatus).as(text + " DELETE").isEqualTo(204);
            expectError(detail(user, id), 404, "NOT_FOUND");
            if (putStatus == 404) {
                assertThat(feelings.countOf(id)).as(text + " 404를 받은 PUT의 감상 행").isZero();
            }
        }
    }
}
