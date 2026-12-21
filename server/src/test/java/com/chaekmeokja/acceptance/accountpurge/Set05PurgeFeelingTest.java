package com.chaekmeokja.acceptance.accountpurge;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * SET-05 지운 계정의 문장 감상({@code highlight_feelings}) 행도 계정 완전 삭제에서 없어진다. 지우지 않은 계정의 감상은 그대로다.
 * 계정 데이터와 시작 시각은 {@link Set05PurgeAllRowsTest}와 같게 {@link PurgeSetup}으로 만들고, 감상은 API로 남긴다.
 */
class Set05PurgeFeelingTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "SET-05 FEEL V19 문장마다 감상을 남긴 계정 A를 지우고 7일 뒤 purge() → highlight_feelings에 A 사용자 행 0, A 문장 ID 행 0 / 지우지 않은 B는 감상 행 1개 그대로, GET feeling 그대로")
    void purgeRemovesFeelingsOfDeletedAccount() {
        PurgeRows rows = new PurgeRows(dataSource);
        FeelingPurgeRows feelings = new FeelingPurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        WorkerResults worker = new WorkerResults(dataSource);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser b = signUp();
        PurgeSetup.Full aFull = PurgeSetup.fullAccount(a, worker, rows, "감상을 지울 계정의 책", clock().now());
        PurgeSetup.Full bFull = PurgeSetup.fullAccount(b, worker, rows, "감상이 남을 계정의 책", clock().now());
        long aId = rows.internalId(a.id());
        long bId = rows.internalId(b.id());
        for (String highlightId : aFull.highlightIds()) {
            expectJson(putFeeling(a, highlightId, 4, List.of("comfort"), "지울 계정의 감상"), 200);
        }
        String bHighlight = bFull.highlightIds().getFirst();
        expectJson(putFeeling(b, bHighlight, 5, List.of("awe"), "남을 계정의 감상"), 200);
        assertThat(feelings.countOfUser(aId))
                .as("준비: A의 문장마다 감상")
                .isPositive()
                .isEqualTo(aFull.highlightIds().size());
        assertThat(feelings.countOfUser(bId)).as("준비: B의 감상 1개").isEqualTo(1);
        List<Long> aHighlights = rows.owned(aId).highlightIds();
        PurgeSetup.deleteAccount(a);

        clock().advance(Duration.ofDays(7));
        purges.purge();

        assertThat(rows.counts(aId).get("users")).as("A users 행").isZero();
        assertThat(feelings.countOfUser(aId)).as("A 사용자의 감상 행").isZero();
        assertThat(feelings.countOfHighlights(aHighlights)).as("A 문장의 감상 행").isZero();
        // 대조: 지우지 않은 B
        assertThat(feelings.countOfUser(bId)).as("B 사용자의 감상 행").isEqualTo(1);
        TestUser bNow = refreshed(b);
        JsonNode feeling = expectJson(
                        bNow.api()
                                .get()
                                .uri("/highlights/{highlightId}", bHighlight)
                                .exchange(),
                        200)
                .get("feeling");
        assertThat(feeling.get("rating").asInt()).isEqualTo(5);
        assertThat(feeling.get("memo").asString()).isEqualTo("남을 계정의 감상");
    }

    /** {@code PUT /highlights/{highlightId}/feeling}. 다른 패키지의 같은 도우미는 package-private이라 따로 둔다 */
    private static RestTestClient.ResponseSpec putFeeling(
            TestUser user, String highlightId, Integer rating, List<String> emotions, String memo) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("rating", rating);
        body.put("emotions", emotions);
        body.put("memo", memo);
        return user.api()
                .put()
                .uri("/highlights/{highlightId}/feeling", highlightId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }
}
