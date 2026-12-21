package com.chaekmeokja.acceptance.reviewlookback;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import com.chaekmeokja.acceptance.support.WorkerResults.Sentence;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-08 글자를 못 읽은 사진·실패한 사진·다시 찍은 사진이 조회에 어떻게 나오는지. {@code ready}가 아닌 사진은
 * {@code sentenceCount: 0}, 배열이 비고, {@code replaced} 사진은 목록에 없다.
 * <p>
 * 워커 결과는 {@link WorkerResults}가 워커처럼 DB에 쓴다. 다시 찍기는 API({@code replacesPhotoId})로 한다.
 */
class Rev08ReviewPhotoStatusTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-08 V6 low_ocr·failed 사진 → 각 status 그대로, sentenceCount 0, 배열 비어 있음")
    void lowOcrAndFailedPhotosHaveNoSentences() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String readyId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String lowOcrId = ReviewSetup.registerPhoto(user, sessionId, 2);
        String failedId = ReviewSetup.registerPhoto(user, sessionId, 3);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(readyId);
        // 글자를 조금 읽었어도 low_ocr이면 문장을 보여 주지 않는다
        worker.finish(
                lowOcrId,
                "low_ocr",
                List.of(
                        Sentence.plain(0).marked("highlighter", 1, "opencv"),
                        Sentence.plain(1).ranked(1)));
        worker.status(failedId, "failed");

        JsonNode review = ReviewRequests.review(user, sessionId);

        for (String id : List.of(lowOcrId, failedId)) {
            JsonNode photo = ReviewRequests.photo(review, id);
            assertThat(photo.get("sentenceCount").asInt()).as(id).isZero();
            assertThat(photo.get("marked").isArray()).as(id).isTrue();
            assertThat(photo.get("marked").isEmpty()).as(id).isTrue();
            assertThat(photo.get("recommended").isArray()).as(id).isTrue();
            assertThat(photo.get("recommended").isEmpty()).as(id).isTrue();
        }
        assertThat(ReviewRequests.photo(review, lowOcrId).get("status").asString())
                .isEqualTo("low_ocr");
        assertThat(ReviewRequests.photo(review, failedId).get("status").asString())
                .isEqualTo("failed");

        // 대조: 같은 세션의 ready 사진은 문장이 나온다
        JsonNode ready = ReviewRequests.photo(review, readyId);
        assertThat(ready.get("status").asString()).isEqualTo("ready");
        assertThat(ready.get("sentenceCount").asInt()).isEqualTo(10);
        assertThat(ready.get("marked")).hasSize(2);
        assertThat(ready.get("recommended")).hasSize(2);
    }

    @Test
    @DisplayName("REV-08 V7 다시 찍은 사진 → 이전 사진은 목록에 없고 새 사진이 같은 shotOrder 자리")
    void retakenPhotoTakesSameSlot() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String firstId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String oldSecondId = ReviewSetup.registerPhoto(user, sessionId, 2);
        String thirdId = ReviewSetup.registerPhoto(user, sessionId, 3);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(firstId);
        worker.standardPhoto(oldSecondId);
        worker.standardPhoto(thirdId);

        String newSecondId = ReviewSetup.retakePhoto(user, sessionId, oldSecondId);

        JsonNode review = ReviewRequests.review(user, sessionId);

        assertThat(ReviewRequests.photoIds(review)).containsExactly(firstId, newSecondId, thirdId);
        assertThat(ReviewRequests.photoIds(review)).doesNotContain(oldSecondId);
        JsonNode retaken = ReviewRequests.photo(review, newSecondId);
        assertThat(retaken.get("shotOrder").asInt()).isEqualTo(2);
        assertThat(retaken.get("status").asString()).isEqualTo("registered");
        assertThat(retaken.get("sentenceCount").asInt()).isZero();
        assertThat(review.get("progress").get("total").asInt()).isEqualTo(3);
        assertThat(review.get("progress").get("ready").asInt()).isEqualTo(2);
    }
}
