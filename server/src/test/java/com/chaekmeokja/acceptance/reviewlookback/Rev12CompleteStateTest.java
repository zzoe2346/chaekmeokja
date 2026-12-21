package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reviewlookback.CompleteSetup.Reviewing;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 완료할 수 있는 세션과 사진 상태(
 * 처리 트랜잭션 1·2번, R3). 세션 상태는 {@code GET /sessions/{id}}로, 행은 {@link HighlightRows}로 본다.
 */
class Rev12CompleteStateTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-01 V28 ready 1장 + registered 1장 → 200, registered 사진의 행 없음 / ready + queued → 409 REVIEW_NOT_READY, 행 없음, 세션 reviewing 그대로. processing도 같음")
    void analysisMustBeFinished() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);

        // ready + registered → 200, registered는 확정에서 빠진다
        String withRegistered = MoreSessions.startSession(user, "한 장은 안 올라간 책");
        String readyId = ReviewSetup.registerPhoto(user, withRegistered, 1);
        String registeredId = ReviewSetup.registerPhoto(user, withRegistered, 2);
        ReviewSetup.endSession(user, withRegistered);
        worker.standardPhoto(readyId);

        expectJson(CompleteRequests.complete(user, withRegistered), 200);
        assertThat(rows.countOfPhoto(registeredId)).isZero();
        assertThat(rows.countOfPhoto(readyId)).isEqualTo(4);
        assertThat(status(user, withRegistered)).isEqualTo("done");

        // ready + queued, ready + processing → 409, 행 없음, reviewing 그대로
        for (String waiting : new String[] {"queued", "processing"}) {
            String sessionId = MoreSessions.startSession(user, waiting + " 사진이 있는 책");
            String ready = ReviewSetup.registerPhoto(user, sessionId, 1);
            String analyzing = ReviewSetup.registerPhoto(user, sessionId, 2);
            ReviewSetup.endSession(user, sessionId);
            worker.standardPhoto(ready);
            worker.status(analyzing, waiting);

            expectError(CompleteRequests.complete(user, sessionId), 409, "REVIEW_NOT_READY");
            assertThat(rows.countOfSession(sessionId)).as(waiting).isZero();
            assertThat(status(user, sessionId)).as(waiting).isEqualTo("reviewing");
            assertThat(rows.reviewCompletedAt(sessionId)).as(waiting).isNull();
        }
    }

    @Test
    @DisplayName("REV-12 V29 열린 세션·사진 없이 끝난 세션에 완료 → 409 INVALID_STATE")
    void sessionMustBeReviewing() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);

        // 열린 세션: 사진은 ready지만 세션이 아직 열려 있다
        String openId = MoreSessions.startSession(user, "아직 읽는 책");
        String photoId = ReviewSetup.registerPhoto(user, openId, 1);
        worker.standardPhoto(photoId);

        expectError(CompleteRequests.complete(user, openId), 409, "INVALID_STATE");
        assertThat(rows.countOfSession(openId)).isZero();
        assertThat(status(user, openId)).isEqualTo("open");

        // 대조: 같은 세션을 끝내 reviewing이 되면 마칠 수 있다
        ReviewSetup.endSession(user, openId);
        expectJson(CompleteRequests.complete(user, openId), 200);

        // 사진 없이 끝난 done 세션
        String doneId = MoreSessions.startSession(user, "사진 없이 끝낸 책");
        assertThat(ReviewSetup.endSession(user, doneId).get("status").asString())
                .isEqualTo("done");

        expectError(CompleteRequests.complete(user, doneId), 409, "INVALID_STATE");
        assertThat(rows.reviewCompletedAt(doneId)).isNull();
    }

    @Test
    @DisplayName(
            "REV-12 V30 사진 1장(ready)인 열린 세션이 6시간 지난 뒤 완료 → 200, 세션 done, endedReason auto / 사진 0장 열린 세션이 6시간 지남 → 409 INVALID_STATE")
    void expiredOpenSessionIsClosedFirst() {
        TestUser withPhoto = signUp();
        String photoSession = MoreSessions.startSession(withPhoto, "자동으로 닫힐 책");
        String photoId = ReviewSetup.registerPhoto(withPhoto, photoSession, 1);
        new WorkerResults(dataSource).standardPhoto(photoId);
        TestUser withoutPhoto = signUp();
        String emptySession = MoreSessions.startSession(withoutPhoto, "사진 없이 닫힐 책");

        clock().advance(Duration.ofHours(6).plusSeconds(1));
        withPhoto = refreshed(withPhoto);
        withoutPhoto = refreshed(withoutPhoto);

        expectJson(CompleteRequests.complete(withPhoto, photoSession), 200);
        JsonNode session = expectJson(
                withPhoto.api().get().uri("/sessions/{sessionId}", photoSession).exchange(), 200);
        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedReason").asString()).isEqualTo("auto");
        assertThat(new HighlightRows(dataSource).reviewCompletedAt(photoSession))
                .isNotNull();

        expectError(CompleteRequests.complete(withoutPhoto, emptySession), 409, "INVALID_STATE");
    }

    @Test
    @DisplayName("REV-12 V39 Idempotency-Key 없음·UUID 아님 → 422 VALIDATION_FAILED, 세션 reviewing 그대로")
    void keyIsRequired() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "키 없이 마칠 책");

        expectError(CompleteRequests.completeWithKey(user, s.sessionId(), null), 422, "VALIDATION_FAILED");
        expectError(CompleteRequests.completeWithKey(user, s.sessionId(), "not-a-uuid"), 422, "VALIDATION_FAILED");
        assertThat(status(user, s.sessionId())).isEqualTo("reviewing");
        assertThat(rows.countOfSession(s.sessionId())).isZero();

        // 대조: UUID 키면 마친다
        expectJson(CompleteRequests.complete(user, s.sessionId()), 200);
        assertThat(status(user, s.sessionId())).isEqualTo("done");
    }

    private static String status(TestUser user, String sessionId) {
        return expectJson(
                        user.api().get().uri("/sessions/{sessionId}", sessionId).exchange(), 200)
                .get("status")
                .asString();
    }
}
