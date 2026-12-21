package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * REV-04 임시 저장은 {@code reviewing} 세션의 분석이 끝난 이 세션 사진에만 된다
 * (2번). 세션 상태를
 * 사진보다 먼저 본다.
 */
class Rev04DraftStateTest extends AcceptanceTest {

    /** 사진이 없는 세션에 보낼 사진 ID. 세션 상태 검사가 먼저라 사진까지 가지 않는다 */
    private static final String NO_SUCH_PHOTO = "ph_nosuchphoto000000000";

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-04 V18 processing 사진에 PUT → 409 REVIEW_NOT_READY / replaced 사진 → 409 INVALID_STATE / 다른 세션의 사진 ID → 404")
    void photoMustBeReadyAndInSession() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        DraftRows rows = new DraftRows(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String readyId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String processingId = ReviewSetup.registerPhoto(user, sessionId, 2);
        String replacedId = ReviewSetup.registerPhoto(user, sessionId, 3);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(readyId);
        worker.status(processingId, "processing");
        worker.standardPhoto(replacedId);
        ReviewSetup.retakePhoto(user, sessionId, replacedId);
        // 같은 사용자의 다른 세션 사진(ready)
        String otherSessionId = MoreSessions.startSession(user, "다른 세션의 책");
        String otherPhotoId = ReviewSetup.registerPhoto(user, otherSessionId, 1);
        ReviewSetup.endSession(user, otherSessionId);
        worker.standardPhoto(otherPhotoId);

        expectError(
                DraftRequests.put(user, sessionId, processingId, DraftRequests.selections()), 409, "REVIEW_NOT_READY");
        expectError(
                DraftRequests.put(user, sessionId, replacedId, DraftRequests.selections(range(1, 1))),
                409,
                "INVALID_STATE");
        expectError(
                DraftRequests.put(user, sessionId, otherPhotoId, DraftRequests.selections(range(1, 1))),
                404,
                "NOT_FOUND");
        assertThat(rows.draftCount(processingId)).isZero();
        assertThat(rows.draftCount(replacedId)).isZero();
        assertThat(rows.draftCount(otherPhotoId)).isZero();

        // 대조: 이 세션의 ready 사진, 다른 세션 사진은 그 세션 경로로는 된다
        expectJson(DraftRequests.put(user, sessionId, readyId, DraftRequests.selections(range(1, 1))), 200);
        expectJson(DraftRequests.put(user, otherSessionId, otherPhotoId, DraftRequests.selections(range(1, 1))), 200);
    }

    @Test
    @DisplayName("REV-04 V20 열린 세션·사진 없이 끝난 done 세션에 PUT → 409 INVALID_STATE, review_drafts 행 없음 / reviewing 세션 → 200")
    void sessionMustBeReviewing() {
        TestUser user = signUp();
        DraftRows rows = new DraftRows(dataSource);

        // 열린 세션: 사진을 등록하고 워커가 ready로 바꿨지만 세션은 아직 열려 있다
        String openId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, openId, 1);
        new WorkerResults(dataSource).standardPhoto(photoId);

        expectError(
                DraftRequests.put(user, openId, photoId, DraftRequests.selections(range(1, 1))), 409, "INVALID_STATE");
        assertThat(rows.draftCount(photoId)).isZero();

        // 대조: 같은 세션을 끝내 reviewing이 되면 같은 사진에 저장된다
        ReviewSetup.endSession(user, openId);
        expectJson(DraftRequests.put(user, openId, photoId, DraftRequests.selections(range(1, 1))), 200);
        assertThat(rows.draftSelections(photoId)).containsExactly(List.of(1, 1));

        // 사진 없이 끝난 done 세션
        String doneId = MoreSessions.startSession(user, "사진 없이 끝낸 책");
        assertThat(ReviewSetup.endSession(user, doneId).get("status").asString())
                .isEqualTo("done");

        expectError(
                DraftRequests.put(user, doneId, NO_SUCH_PHOTO, DraftRequests.selections(range(1, 1))),
                409,
                "INVALID_STATE");
        assertThat(rows.draftCountOfSession(doneId)).isZero();
    }
}
