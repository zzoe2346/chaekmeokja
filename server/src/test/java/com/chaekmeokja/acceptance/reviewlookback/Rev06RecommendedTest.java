package com.chaekmeokja.acceptance.reviewlookback;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import com.chaekmeokja.acceptance.support.WorkerResults.Sentence;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-06 추천 문장은 {@code llm_rank} 순으로 보고 표시 묶음에 든 문장을 뺀 뒤 위에서 2개, 늘 한 문장이다
 * (P-REV-02).
 * <p>
 * 워커 결과는 {@link WorkerResults}가 워커처럼 DB에 쓴다.
 */
class Rev06RecommendedTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-06 P-REV-02 V5 표준 사진 → recommended가 [5], [8](2번은 표시라 빠짐), otherSentenceCount 5 / 표시 없는 사진(순위 1=2, 2=5) → [2], [5]")
    void recommendedSkipsMarkedAndKeepsTwo() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String standardId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String unmarkedId = ReviewSetup.registerPhoto(user, sessionId, 2);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(standardId);
        List<Sentence> unmarked = new ArrayList<>();
        for (int idx = 0; idx < 10; idx++) {
            unmarked.add(Sentence.plain(idx));
        }
        unmarked.set(2, Sentence.plain(2).ranked(1));
        unmarked.set(5, Sentence.plain(5).ranked(2));
        worker.finish(unmarkedId, "ready", unmarked);

        JsonNode review = ReviewRequests.review(user, sessionId);

        JsonNode standard = ReviewRequests.photo(review, standardId);
        JsonNode recommended = standard.get("recommended");
        assertThat(recommended).hasSize(2);
        assertThat(recommended.get(0).get("start").asInt()).isEqualTo(5);
        assertThat(recommended.get(0).get("end").asInt()).isEqualTo(5);
        assertThat(recommended.get(0).get("text").asString()).isEqualTo("페이지의 5번 문장입니다.");
        assertThat(recommended.get(1).get("start").asInt()).isEqualTo(8);
        assertThat(recommended.get(1).get("end").asInt()).isEqualTo(8);
        assertThat(recommended.get(1).get("text").asString()).isEqualTo("페이지의 8번 문장입니다.");
        assertThat(standard.get("sentenceCount").asInt()).isEqualTo(10);
        assertThat(standard.get("otherSentenceCount").asInt()).isEqualTo(5);

        JsonNode plainRecommended = ReviewRequests.photo(review, unmarkedId).get("recommended");
        assertThat(plainRecommended).hasSize(2);
        assertThat(plainRecommended.get(0).get("start").asInt()).isEqualTo(2);
        assertThat(plainRecommended.get(0).get("end").asInt()).isEqualTo(2);
        assertThat(plainRecommended.get(1).get("start").asInt()).isEqualTo(5);
        assertThat(plainRecommended.get(1).get("end").asInt()).isEqualTo(5);
    }
}
