package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.body;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.put;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 세 칸이 모두 비면(rating null, emotions [], memo "") 감상을 지운다. 응답은 {@code feeling: null}이고 {@code highlight_feelings} 행이
 * 없어진다. 한 칸이라도 남으면 지우지 않는다.
 */
class FeelClearTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "FEEL V11 감상이 있는 문장에 {rating: null, emotions: [], memo: \"\"} / {} / {rating: null, emotions: null, memo: null} → 200 feeling: null, GET feeling: null, highlight_feelings 행 0")
    void allEmptyDeletesFeeling() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user,
                worker,
                MySentenceSetup.addBook(user, "감상을 지울 책"),
                Page.of("빈 칸으로 지울 문장", "빈 본문으로 지울 문장", "null로 지울 문장"));
        Map<String, Map<String, Object>> cases = new LinkedHashMap<>();
        cases.put(rows.confirmed(c.sessionId(), "빈 칸으로 지울 문장"), body(null, List.of(), ""));
        cases.put(rows.confirmed(c.sessionId(), "빈 본문으로 지울 문장"), new LinkedHashMap<>());
        cases.put(rows.confirmed(c.sessionId(), "null로 지울 문장"), body(null, null, null));

        for (Map.Entry<String, Map<String, Object>> e : cases.entrySet()) {
            String id = e.getKey();
            expectJson(save(user, id, 4, List.of("comfort", "awe"), "곧 지울 감상"), 200);
            // 대조: 지우기 전에는 감상이 있다
            assertThat(expectJson(detail(user, id), 200)
                            .get("feeling")
                            .get("memo")
                            .asString())
                    .isEqualTo("곧 지울 감상");
            assertThat(feelings.countOf(id)).isEqualTo(1);

            JsonNode cleared = expectJson(put(user, id, e.getValue()), 200);

            assertThat(cleared.get("id").asString()).as(e.getValue().toString()).isEqualTo(id);
            assertThat(cleared.has("feeling")).as(e.getValue().toString()).isTrue();
            assertThat(cleared.get("feeling").isNull())
                    .as(e.getValue().toString())
                    .isTrue();
            assertThat(expectJson(detail(user, id), 200).get("feeling").isNull())
                    .as(e.getValue().toString())
                    .isTrue();
            assertThat(feelings.countOf(id)).as(e.getValue().toString()).isZero();
        }
    }

    @Test
    @DisplayName(
            "FEEL V12 한 칸만 남김: {rating: 1, [], \"\"} / {null, [reflection], \"\"} / {null, [], \"한 줄\"} → 200, feeling 그 값으로 남음, 행 1개")
    void oneFilledFieldKeepsFeeling() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user,
                worker,
                MySentenceSetup.addBook(user, "한 칸만 남길 책"),
                Page.of("울림만 남는 문장", "감정만 남는 문장", "감상만 남는 문장"));
        String ratingOnly = rows.confirmed(c.sessionId(), "울림만 남는 문장");
        String emotionOnly = rows.confirmed(c.sessionId(), "감정만 남는 문장");
        String memoOnly = rows.confirmed(c.sessionId(), "감상만 남는 문장");
        for (String id : List.of(ratingOnly, emotionOnly, memoOnly)) {
            expectJson(save(user, id, 4, List.of("comfort", "awe"), "처음 남긴 감상"), 200);
        }

        JsonNode r = expectJson(save(user, ratingOnly, 1, List.of(), ""), 200).get("feeling");
        assertThat(r.get("rating").asInt()).isEqualTo(1);
        assertThat(r.get("emotions")).isEmpty();
        assertThat(r.get("memo").asString()).isEqualTo("");

        JsonNode e = expectJson(save(user, emotionOnly, null, List.of("reflection"), ""), 200)
                .get("feeling");
        assertThat(e.get("rating").isNull()).isTrue();
        assertThat(emotions(e)).containsExactly("reflection");
        assertThat(e.get("memo").asString()).isEqualTo("");

        JsonNode m =
                expectJson(save(user, memoOnly, null, List.of(), "한 줄"), 200).get("feeling");
        assertThat(m.get("rating").isNull()).isTrue();
        assertThat(m.get("emotions")).isEmpty();
        assertThat(m.get("memo").asString()).isEqualTo("한 줄");

        for (String id : List.of(ratingOnly, emotionOnly, memoOnly)) {
            assertThat(expectJson(detail(user, id), 200).get("feeling").isNull())
                    .isFalse();
            assertThat(feelings.countOf(id)).isEqualTo(1);
        }
    }

    @Test
    @DisplayName("FEEL V13 감상이 없는 문장에 세 칸 빈 PUT을 두 번 → 둘 다 200 feeling: null, 행 0")
    void clearingWithoutFeelingIsHarmless() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "비울 것이 없는 책"), Page.of("감상이 없는 문장"));
        String id = rows.confirmed(c.sessionId(), "감상이 없는 문장");

        for (int i = 0; i < 2; i++) {
            JsonNode cleared = expectJson(save(user, id, null, List.of(), ""), 200);
            assertThat(cleared.get("id").asString()).isEqualTo(id);
            assertThat(cleared.get("feeling").isNull()).isTrue();
        }
        assertThat(feelings.countOf(id)).isZero();
    }
}
