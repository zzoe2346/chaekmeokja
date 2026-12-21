package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 내 문장 목록({@code GET /highlights})의 줄마다 감상 요약(울림, 감정)이 붙는다(12-01). 한 줄 감상은 상세에만 있다.
 */
class FeelListTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "FEEL V22 감상 남긴 문장과 안 남긴 문장 GET /highlights → 남긴 줄 feeling {rating 5, emotions [awe, resolve]}, memo 없음 / 대조: 안 남긴 줄 feeling null")
    void listShowsFeelingBrief() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user,
                worker,
                MySentenceSetup.addBook(user, "목록 감상 책"),
                Page.of("감상을 남긴 문장", "감상이 없는 문장").highlighted());
        String felt = rows.confirmed(c.sessionId(), "감상을 남긴 문장");
        String plain = rows.confirmed(c.sessionId(), "감상이 없는 문장");
        expectJson(save(user, felt, 5, List.of("awe", "resolve"), "목록에는 안 나갈 감상"), 200);

        JsonNode body = expectJson(user.api().get().uri("/highlights").exchange(), 200);

        Map<String, JsonNode> byId = new HashMap<>();
        body.get("items").forEach(item -> byId.put(item.get("id").asString(), item));
        JsonNode feeling = byId.get(felt).get("feeling");
        assertThat(feeling.get("rating").asInt()).isEqualTo(5);
        assertThat(emotions(feeling)).containsExactly("awe", "resolve");
        assertThat(feeling.has("memo")).isFalse();
        assertThat(byId.get(plain).has("feeling")).isTrue();
        assertThat(byId.get(plain).get("feeling").isNull()).isTrue();
    }
}
