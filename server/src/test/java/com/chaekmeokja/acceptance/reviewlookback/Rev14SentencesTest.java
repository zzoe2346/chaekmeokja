package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-14 표시하지 않은 문장도 고른다: {@code GET /photos/{photoId}/sentences}가 페이지 문장 전체를 {@code idx} 순으로,
 * 표시·추천 꼬리표와 함께 준다.
 * <p>
 * 워커 결과는 {@link WorkerResults}가 워커처럼 DB에 쓴다. 다시 찍기는 API({@code replacesPhotoId})로 한다.
 */
class Rev14SentencesTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-14 V9 표준 사진 → 10개 idx 순, marked는 1·2·6, recommended는 5·8만 true / 분석 전 사진 → sentences []")
    void allSentencesWithTags() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String standardId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String registeredId = ReviewSetup.registerPhoto(user, sessionId, 2);
        String processingId = ReviewSetup.registerPhoto(user, sessionId, 3);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(standardId);
        worker.status(processingId, "processing");

        JsonNode body = expectJson(PhotoViewRequests.sentences(user, standardId), 200);

        JsonNode sentences = body.get("sentences");
        assertThat(sentences).hasSize(10);
        List<Integer> idxs = new ArrayList<>();
        List<Integer> marked = new ArrayList<>();
        List<Integer> recommended = new ArrayList<>();
        for (JsonNode s : sentences) {
            int idx = s.get("idx").asInt();
            idxs.add(idx);
            assertThat(s.get("text").asString()).as("idx %d", idx).isEqualTo(WorkerResults.text(idx));
            assertThat(s.get("marked").isBoolean()).as("idx %d marked", idx).isTrue();
            assertThat(s.get("recommended").isBoolean())
                    .as("idx %d recommended", idx)
                    .isTrue();
            if (s.get("marked").asBoolean()) {
                marked.add(idx);
            }
            if (s.get("recommended").asBoolean()) {
                recommended.add(idx);
            }
        }
        assertThat(idxs).containsExactly(0, 1, 2, 3, 4, 5, 6, 7, 8, 9);
        assertThat(marked).containsExactly(1, 2, 6);
        // 2번은 순위 1이지만 표시라 추천이 아니고, 9번은 위 2개 밖이다
        assertThat(recommended).containsExactly(5, 8);

        // 분석 전 사진(아직 안 올라감, 워커가 분석 중)은 빈 목록
        for (String id : List.of(registeredId, processingId)) {
            JsonNode before = expectJson(PhotoViewRequests.sentences(user, id), 200);
            assertThat(before.get("sentences").isArray()).as(id).isTrue();
            assertThat(before.get("sentences").isEmpty()).as(id).isTrue();
        }
    }

    @Test
    @DisplayName("REV-14 V10 replaced 사진 → 409 INVALID_STATE / 같은 세션의 ready 사진 → 200")
    void replacedPhotoIsInvalidState() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String oldId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String readyId = ReviewSetup.registerPhoto(user, sessionId, 2);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(oldId);
        worker.standardPhoto(readyId);
        ReviewSetup.retakePhoto(user, sessionId, oldId);

        expectError(PhotoViewRequests.sentences(user, oldId), 409, "INVALID_STATE");

        // 대조: 같은 세션의 ready 사진은 문장이 나온다
        JsonNode ready = expectJson(PhotoViewRequests.sentences(user, readyId), 200);
        assertThat(ready.get("sentences")).hasSize(10);
    }
}
