package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reviewlookback.CompleteSetup.Reviewing;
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
 * 이미 마친 세션에 다른 키로 완료를 보내면 그 세션의 확정 문장으로 같은 응답을 다시 준다
 * ( 처리 트랜잭션 1번, ADR 0010 7번).
 * <p>
 * 동시 요청은 {@link Concurrently}로 보낸다. 완료는 사용자 토큰 잠금이 아니라 세션 행 잠금을 쓰므로 {@code UserTokenQueue}가 맞지 않는다.
 * 같은 세션 행을 다섯 요청이 함께 잠그는 조합이다.
 */
class Rev12AlreadyCompletedTest extends AcceptanceTest {

    private static final int ROUNDS = 10;

    private static final int THREADS = 5;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-12 V32 마친 세션에 새 키로 완료 → 200, 첫 응답과 같은 savedCount·highlightIds, highlights 행 수 그대로")
    void completedSessionAnswersAgain() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "다시 마칠 책");

        JsonNode first = CompleteRequests.completed(user, s.sessionId());
        // 대조: 첫 완료는 표준 사진의 확정 2개를 만든다(V22)
        assertThat(first.get("savedCount").asInt()).isEqualTo(2);
        assertThat(rows.countOfSession(s.sessionId())).isEqualTo(4);

        JsonNode again = expectJson(CompleteRequests.complete(user, s.sessionId()), 200);

        assertThat(again.get("savedCount").asInt())
                .isEqualTo(first.get("savedCount").asInt());
        assertThat(CompleteRequests.highlightIds(again)).isEqualTo(CompleteRequests.highlightIds(first));
        assertThat(rows.countOfSession(s.sessionId())).isEqualTo(4);
    }

    @Test
    @DisplayName("REV-12 V37 다른 키로 동시에 다섯 번 × 10회 → 모두 200, 같은 highlightIds, confirmed 행은 한 번 몫")
    void concurrentCompletionsWithDifferentKeys() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);

        for (int round = 0; round < ROUNDS; round++) {
            Reviewing s = CompleteSetup.standard(user, worker, "겹쳐 다섯 번 마칠 책 " + round);

            List<ApiResponse> responses =
                    Concurrently.run(THREADS, i -> ApiResponse.of(CompleteRequests.complete(user, s.sessionId())));

            String at = "회차 " + round;
            assertThat(responses.stream().map(ApiResponse::status).toList())
                    .as(at + " 상태")
                    .containsExactly(200, 200, 200, 200, 200);
            List<List<String>> ids = responses.stream()
                    .map(r -> CompleteRequests.highlightIds(r.body()))
                    .distinct()
                    .toList();
            assertThat(ids).as(at + " highlightIds").hasSize(1);
            // 표준 사진은 draft 없이 확정 2개(V22)
            assertThat(rows.ofPhoto(s.photoId(), "confirmed"))
                    .as(at + " confirmed 행")
                    .hasSize(2);
            assertThat(ids.get(0))
                    .as(at + " highlightIds가 confirmed 행")
                    .containsExactlyInAnyOrderElementsOf(rows.ofPhoto(s.photoId(), "confirmed").stream()
                            .map(HighlightRows.Row::publicId)
                            .toList());
        }
    }
}
