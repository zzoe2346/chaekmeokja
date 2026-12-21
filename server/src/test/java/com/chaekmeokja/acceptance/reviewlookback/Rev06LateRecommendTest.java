package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import com.chaekmeokja.acceptance.support.WorkerResults.Sentence;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * AI 추천을 버튼으로 받기. 워커는 분석에서 추천을 고르지 않는다(사진 추천 상태 {@code none}). 사용자가
 * {@code POST /sessions/{sessionId}/review/photos/{photoId}/recommendation}을 부르면 서버가 {@code pending}으로 바꾸고
 * {@code rank_photo} 작업을 넣는다. 워커가 순위를 채우고 {@code done}으로 바꾼다.
 * <p>
 * 워커의 쓰기({@code llm_rank}, {@code rank_status = done})는 API로 만들 수 없어 이 파일이 DB에 직접 쓴다.
 */
class Rev06LateRecommendTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "LATE-REC 받기 전 → recommendation none, recommended 빈 목록, pollAfterMs null / 받기 → 200 pending, rank_photo 1개, 조회 pending·pollAfterMs 2000 / 다시 받기 → 200 pending, 작업 그대로 1개 / 워커가 끝냄 → done, recommended [5], [8], otherSentenceCount 5, pollAfterMs null, 받기 → 200 done")
    void requestRecommendationFlow() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).finish(photoId, "ready", unrankedStandard());

        JsonNode before = ReviewRequests.review(user, sessionId);

        JsonNode none = ReviewRequests.photo(before, photoId);
        assertThat(none.get("recommendation").asString()).isEqualTo("none");
        assertThat(none.get("recommended")).isEmpty();
        assertThat(none.get("otherSentenceCount").asInt()).isEqualTo(7);
        assertThat(before.get("pollAfterMs").isNull()).isTrue();

        JsonNode requested = expectJson(request(user, sessionId, photoId), 200);

        assertThat(requested.get("recommendation").asString()).isEqualTo("pending");
        assertThat(rankJobs(photoId)).isEqualTo(1);
        JsonNode pending = ReviewRequests.review(user, sessionId);
        assertThat(ReviewRequests.photo(pending, photoId).get("recommendation").asString())
                .isEqualTo("pending");
        assertThat(ReviewRequests.photo(pending, photoId).get("recommended")).isEmpty();
        assertThat(pending.get("pollAfterMs").asInt()).isEqualTo(2000);

        JsonNode again = expectJson(request(user, sessionId, photoId), 200);

        assertThat(again.get("recommendation").asString()).isEqualTo("pending");
        assertThat(rankJobs(photoId)).isEqualTo(1);

        workerRanked(photoId);

        JsonNode done = ReviewRequests.review(user, sessionId);
        JsonNode ranked = ReviewRequests.photo(done, photoId);
        assertThat(ranked.get("recommendation").asString()).isEqualTo("done");
        assertThat(ranked.get("recommended")).hasSize(2);
        assertThat(ranked.get("recommended").get(0).get("start").asInt()).isEqualTo(5);
        assertThat(ranked.get("recommended").get(1).get("start").asInt()).isEqualTo(8);
        assertThat(ranked.get("otherSentenceCount").asInt()).isEqualTo(5);
        assertThat(done.get("pollAfterMs").isNull()).isTrue();
        assertThat(expectJson(request(user, sessionId, photoId), 200)
                        .get("recommendation")
                        .asString())
                .isEqualTo("done");
        assertThat(rankJobs(photoId)).isEqualTo(1);
    }

    @Test
    @DisplayName(
            "LATE-REC 독서를 마치기 전(open) 세션의 ready 사진에 받기 → 200 pending, rank_photo 1개, 조회 pending·pollAfterMs 2000. 대조: 마친 뒤 되짚어 보기(reviewing)에서도 같은 사진은 pending, 작업 그대로 1개")
    void requestRecommendationWhileReading() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        new WorkerResults(dataSource).finish(photoId, "ready", unrankedStandard());

        JsonNode requested = expectJson(request(user, sessionId, photoId), 200);

        assertThat(requested.get("recommendation").asString()).isEqualTo("pending");
        assertThat(rankJobs(photoId)).isEqualTo(1);
        JsonNode pending = ReviewRequests.review(user, sessionId);
        assertThat(pending.get("status").asString()).isEqualTo("open");
        assertThat(ReviewRequests.photo(pending, photoId).get("recommendation").asString())
                .isEqualTo("pending");
        assertThat(pending.get("pollAfterMs").asInt()).isEqualTo(2000);

        ReviewSetup.endSession(user, sessionId);

        JsonNode afterEnd = expectJson(request(user, sessionId, photoId), 200);
        assertThat(afterEnd.get("recommendation").asString()).isEqualTo("pending");
        assertThat(rankJobs(photoId)).isEqualTo(1);
    }

    @Test
    @DisplayName("LATE-REC 같은 사진에 받기 동시 다섯 번 → 모두 200 pending, rank_photo 작업 1개")
    void concurrentRequestsMakeOneJob() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).finish(photoId, "ready", unrankedStandard());

        List<ApiResponse> responses = Concurrently.run(5, i -> ApiResponse.of(request(user, sessionId, photoId)));

        assertThat(responses.stream().map(ApiResponse::status).toList()).containsExactly(200, 200, 200, 200, 200);
        assertThat(responses.stream()
                        .map(r -> r.body().get("recommendation").asString())
                        .distinct()
                        .toList())
                .containsExactly("pending");
        assertThat(rankJobs(photoId)).isEqualTo(1);
    }

    @Test
    @DisplayName(
            "LATE-REC 받기: 남의 사진 → 404 NOT_FOUND / 읽는 중 사진 → 409 REVIEW_NOT_READY / 못 읽은 사진 → 409 INVALID_STATE, 조회 recommendation unavailable / 대조: 내 ready 사진 → 200")
    void requestRejectsWrongPhotos() {
        TestUser user = signUp();
        TestUser other = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String readyId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String processingId = ReviewSetup.registerPhoto(user, sessionId, 2);
        String lowOcrId = ReviewSetup.registerPhoto(user, sessionId, 3);
        ReviewSetup.endSession(user, sessionId);
        worker.finish(readyId, "ready", unrankedStandard());
        worker.status(processingId, "processing");
        worker.finish(lowOcrId, "low_ocr", List.of());

        expectError(request(other, sessionId, readyId), 404, "NOT_FOUND");
        expectError(request(user, sessionId, processingId), 409, "REVIEW_NOT_READY");
        expectError(request(user, sessionId, lowOcrId), 409, "INVALID_STATE");
        assertThat(rankJobs(readyId) + rankJobs(processingId) + rankJobs(lowOcrId))
                .isZero();
        JsonNode review = ReviewRequests.review(user, sessionId);
        assertThat(ReviewRequests.photo(review, lowOcrId).get("recommendation").asString())
                .isEqualTo("unavailable");

        expectJson(request(user, sessionId, readyId), 200);
        assertThat(rankJobs(readyId)).isEqualTo(1);
    }

    @Test
    @DisplayName("LATE-REC 추천을 고르는 중인 사진이 있는 세션에 완료 → 200, 세션 done (추천 여부와 무관하게 마칠 수 있다)")
    void completeDoesNotWaitForRecommend() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).finish(photoId, "ready", unrankedStandard());
        expectJson(request(user, sessionId, photoId), 200);

        JsonNode completed = CompleteRequests.completed(user, sessionId);

        assertThat(completed.get("savedCount").asInt()).isEqualTo(2);
        assertThat(ReviewRequests.review(user, sessionId).get("status").asString())
                .isEqualTo("done");
    }

    @Test
    @DisplayName("LATE-REC 이 기능 전에 분석 때 순위를 받은 사진(추천 상태 none, llm_rank 있음) → recommendation done, recommended [5], [8]")
    void rankedBeforeIsDone() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).standardPhoto(photoId);

        JsonNode photo = ReviewRequests.photo(ReviewRequests.review(user, sessionId), photoId);

        assertThat(photo.get("recommendation").asString()).isEqualTo("done");
        assertThat(photo.get("recommended")).hasSize(2);
        assertThat(photo.get("recommended").get(0).get("start").asInt()).isEqualTo(5);
        assertThat(photo.get("recommended").get(1).get("start").asInt()).isEqualTo(8);
    }

    /** {@code POST /sessions/{sessionId}/review/photos/{photoId}/recommendation} */
    private static RestTestClient.ResponseSpec request(TestUser user, String sessionId, String photoId) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/review/photos/{photoId}/recommendation", sessionId, photoId)
                .exchange();
    }

    /** 표준 사진의 문장과 표시 그대로, 추천 순위만 없다(워커가 분석에서 고르지 않음) */
    private static List<Sentence> unrankedStandard() {
        List<Sentence> sentences = new ArrayList<>();
        for (Sentence s : WorkerResults.standardSentences()) {
            sentences.add(new Sentence(s.idx(), s.rawText(), null, s.markType(), s.markGroup(), s.markDetectedBy()));
        }
        return sentences;
    }

    /** 워커처럼 표준 순위(1=2번, 2=5번, 3=8번, 4=9번)를 쓰고 추천 상태를 done으로 */
    private void workerRanked(String photoId) {
        JdbcTemplate jdbc = new JdbcTemplate(dataSource);
        int[][] ranks = {{2, 1}, {5, 2}, {8, 3}, {9, 4}};
        for (int[] rank : ranks) {
            jdbc.update("""
					UPDATE page_sentences SET llm_rank = ?
					WHERE idx = ? AND image_id = (SELECT id FROM page_images WHERE public_id = ?)
					""", rank[1], rank[0], photoId);
        }
        assertThat(jdbc.update("UPDATE page_images SET rank_status = 'done' WHERE public_id = ?", photoId))
                .isEqualTo(1);
    }

    /** 그 사진의 {@code rank_photo} 작업 수 */
    private int rankJobs(String photoId) {
        return new JdbcTemplate(dataSource).queryForObject("""
				SELECT count(*) FROM processing_jobs j JOIN page_images p ON p.id = j.image_id
				WHERE j.job_type = 'rank_photo' AND p.public_id = ?
				""", Integer.class, photoId);
    }
}
