package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.body;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.put;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.LinkedHashMap;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 감상은 문장 주인만 읽고 쓴다. 남의 문장은 GET·PUT 모두 404이고(있는지 알리지 않는다), 남이 보낸 PUT은 주인의 감상을 바꾸지도 지우지도
 * 않는다. [위험: 데이터노출]
 */
class FeelAccessTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "FEEL V14 남의 문장 GET → 404 / PUT(저장·세 칸 빈 지우기) → 404, 주인의 감상 그대로, 감상 없던 문장은 행 0 / 대조: 주인 GET → 200 feeling, 주인 PUT → 200")
    void othersSentenceIsHidden() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser owner = signUp();
        TestUser stranger = signUp();
        Completed c = MySentenceSetup.complete(
                owner,
                worker,
                MySentenceSetup.addBook(owner, "주인의 감상 책"),
                Page.of("주인이 감상을 남긴 문장", "주인이 아직 감상을 남기지 않은 문장"));
        String felt = rows.confirmed(c.sessionId(), "주인이 감상을 남긴 문장");
        String blank = rows.confirmed(c.sessionId(), "주인이 아직 감상을 남기지 않은 문장");
        expectJson(save(owner, felt, 5, List.of("awe"), "주인만 아는 감상"), 200);

        expectError(detail(stranger, felt), 404, "NOT_FOUND");
        expectError(save(stranger, felt, 1, List.of("question"), "남이 덮어쓴 감상"), 404, "NOT_FOUND");
        expectError(put(stranger, felt, new LinkedHashMap<>()), 404, "NOT_FOUND");
        expectError(put(stranger, felt, body(null, List.of(), "")), 404, "NOT_FOUND");
        expectError(detail(stranger, blank), 404, "NOT_FOUND");
        expectError(save(stranger, blank, 2, List.of("comfort"), "남이 새로 쓴 감상"), 404, "NOT_FOUND");

        JsonNode kept = expectJson(detail(owner, felt), 200).get("feeling");
        assertThat(kept.get("rating").asInt()).isEqualTo(5);
        assertThat(emotions(kept)).containsExactly("awe");
        assertThat(kept.get("memo").asString()).isEqualTo("주인만 아는 감상");
        assertThat(feelings.countOf(felt)).isEqualTo(1);
        assertThat(expectJson(detail(owner, blank), 200).get("feeling").isNull())
                .isTrue();
        assertThat(feelings.countOf(blank)).isZero();

        // 대조: 주인은 자기 문장에 쓴다
        JsonNode mine = expectJson(save(owner, blank, 2, List.of("comfort"), "주인이 쓴 감상"), 200)
                .get("feeling");
        assertThat(mine.get("memo").asString()).isEqualTo("주인이 쓴 감상");
        assertThat(feelings.countOf(blank)).isEqualTo(1);
    }

    @Test
    @DisplayName(
            "FEEL V15 dismissed 문장·없는 ID에 PUT → 404 NOT_FOUND, dismissed 문장 행 0 / 대조: 같은 사진의 confirmed 문장 PUT → 200")
    void dismissedOrMissingSentenceIsNotFound() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user,
                worker,
                MySentenceSetup.addBook(user, "고르지 않은 문장 책"),
                Page.of("고른 문장").withDismissed("고르지 않은 표시 문장"));
        String picked = rows.confirmed(c.sessionId(), "고른 문장");
        String dismissed = rows.id(c.sessionId(), "dismissed", "고르지 않은 표시 문장");

        expectError(save(user, dismissed, 3, List.of("insight"), "고르지 않은 문장의 감상"), 404, "NOT_FOUND");
        assertThat(feelings.countOf(dismissed)).isZero();
        expectError(save(user, "hl_doesnotexist0000", 3, List.of("insight"), "없는 문장의 감상"), 404, "NOT_FOUND");

        assertThat(expectJson(save(user, picked, 3, List.of("insight"), "고른 문장의 감상"), 200)
                        .get("feeling")
                        .get("memo")
                        .asString())
                .isEqualTo("고른 문장의 감상");
    }

    @Test
    @DisplayName(
            "FEEL V16 로그인하지 않았거나 발급하지 않은 토큰으로 PUT /highlights/{id}/feeling → 401 UNAUTHORIZED, 행 0 / 대조: 주인 토큰 → 200")
    void putRequiresLogin() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "로그인 볼 감상 책"), Page.of("로그인을 볼 문장"));
        String id = rows.confirmed(c.sessionId(), "로그인을 볼 문장");

        expectLoginRequired(
                api(),
                client -> client.put()
                        .uri("/highlights/{highlightId}/feeling", id)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(body(4, List.of("comfort"), "토큰 없이 보낸 감상"))
                        .exchange());
        assertThat(feelings.countOf(id)).isZero();

        expectJson(save(user, id, 4, List.of("comfort"), "토큰으로 보낸 감상"), 200);
        assertThat(feelings.countOf(id)).isEqualTo(1);
    }
}
