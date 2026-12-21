package com.chaekmeokja.acceptance.reviewlookback;

import static org.assertj.core.api.Assertions.assertThat;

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
 * REV-01·15 되짚어 보기 조회가 사진을 {@code shotOrder} 순으로, 분석 중이면 다시 부를 간격과 함께 준다.
 * <p>
 * 사진은 API로 등록하고 세션을 끝내 {@code reviewing}으로 만든다. 워커 결과(문장, 사진 상태)는 {@link WorkerResults}가
 * 워커처럼 DB에 쓴다.
 */
class Rev01ReviewPhotosTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-01 V1 사진 3장(shotOrder 3·1·2로 등록), 둘은 ready, 하나는 processing → 200, shotOrder 1·2·3 순, progress {3, 2}, pollAfterMs 2000, 분석 중 사진은 빈 배열 / 셋 다 ready → pollAfterMs null")
    void photosInShotOrderWithPolling() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String third = ReviewSetup.registerPhoto(user, sessionId, 3);
        String first = ReviewSetup.registerPhoto(user, sessionId, 1);
        String second = ReviewSetup.registerPhoto(user, sessionId, 2);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(third);
        worker.standardPhoto(first);
        worker.status(second, "processing");

        JsonNode review = ReviewRequests.review(user, sessionId);

        assertThat(review.get("sessionId").asString()).isEqualTo(sessionId);
        assertThat(review.get("status").asString()).isEqualTo("reviewing");
        assertThat(ReviewRequests.photoIds(review)).containsExactly(first, second, third);
        List<Integer> shotOrders = review.get("photos")
                .valueStream()
                .map(p -> p.get("shotOrder").asInt())
                .toList();
        assertThat(shotOrders).containsExactly(1, 2, 3);
        assertThat(review.get("progress").get("total").asInt()).isEqualTo(3);
        assertThat(review.get("progress").get("ready").asInt()).isEqualTo(2);
        assertThat(review.get("pollAfterMs").asInt()).isEqualTo(2000);

        JsonNode processing = ReviewRequests.photo(review, second);
        assertThat(processing.get("status").asString()).isEqualTo("processing");
        assertThat(processing.get("sentenceCount").asInt()).isZero();
        assertThat(processing.get("marked").isArray()).isTrue();
        assertThat(processing.get("marked").isEmpty()).isTrue();
        assertThat(processing.get("recommended").isArray()).isTrue();
        assertThat(processing.get("recommended").isEmpty()).isTrue();

        // 대조: ready 사진은 문장이 나온다
        JsonNode ready = ReviewRequests.photo(review, first);
        assertThat(ready.get("status").asString()).isEqualTo("ready");
        assertThat(ready.get("sentenceCount").asInt()).isEqualTo(10);
        assertThat(ready.get("marked").isEmpty()).isFalse();

        // 워커가 남은 사진도 마친다
        worker.standardPhoto(second);

        JsonNode allReady = ReviewRequests.review(user, sessionId);
        assertThat(allReady.has("pollAfterMs")).isTrue();
        assertThat(allReady.get("pollAfterMs").isNull()).isTrue();
        assertThat(allReady.get("progress").get("total").asInt()).isEqualTo(3);
        assertThat(allReady.get("progress").get("ready").asInt()).isEqualTo(3);
        assertThat(ReviewRequests.photoIds(allReady)).containsExactly(first, second, third);
    }

    @Test
    @DisplayName("REV-15 V2 ready 1장 + registered 1장 → pollAfterMs null, registered 사진이 status registered로 나옴")
    void registeredPhotoDoesNotAskForPolling() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String readyId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String registeredId = ReviewSetup.registerPhoto(user, sessionId, 2);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(readyId);

        JsonNode review = ReviewRequests.review(user, sessionId);

        assertThat(review.has("pollAfterMs")).isTrue();
        assertThat(review.get("pollAfterMs").isNull()).isTrue();
        assertThat(ReviewRequests.photoIds(review)).containsExactly(readyId, registeredId);
        JsonNode registered = ReviewRequests.photo(review, registeredId);
        assertThat(registered.get("status").asString()).isEqualTo("registered");
        assertThat(registered.get("sentenceCount").asInt()).isZero();
        assertThat(ReviewRequests.photo(review, readyId).get("status").asString())
                .isEqualTo("ready");
    }
}
