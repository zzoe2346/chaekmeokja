package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 남의 세션·사진에는 닿지 않는다: 남의 사진의 다른 문장·원본 보기, 남의 세션 경로로 보낸 임시 저장은 {@code 404 NOT_FOUND}.
 */
class Rev14OtherUserPhotoTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-14 V48 남의 사진에 다른 문장·원본 보기 → 404 / 남의 세션 경로에 내 사진 ID로 PUT → 404")
    void otherUsersPhotoAndSessionAreHidden() {
        WorkerResults worker = new WorkerResults(dataSource);
        DraftRows rows = new DraftRows(dataSource);
        TestUser owner = signUp();
        String ownerSessionId = ReviewSetup.startSession(owner);
        String ownerPhotoId = ReviewSetup.registerPhoto(owner, ownerSessionId, 1);
        ReviewSetup.endSession(owner, ownerSessionId);
        worker.standardPhoto(ownerPhotoId);
        TestUser me = signUp();
        String mySessionId = ReviewSetup.startSession(me);
        String myPhotoId = ReviewSetup.registerPhoto(me, mySessionId, 1);
        ReviewSetup.endSession(me, mySessionId);
        worker.standardPhoto(myPhotoId);

        expectError(PhotoViewRequests.sentences(me, ownerPhotoId), 404, "NOT_FOUND");
        expectError(PhotoViewRequests.image(me, ownerPhotoId), 404, "NOT_FOUND");
        expectError(
                DraftRequests.put(me, ownerSessionId, myPhotoId, DraftRequests.selections(range(1, 1))),
                404,
                "NOT_FOUND");
        assertThat(rows.draftCount(myPhotoId)).isZero();
        assertThat(rows.draftCountOfSession(ownerSessionId)).isZero();

        // 대조: 주인은 된다
        assertThat(expectJson(PhotoViewRequests.sentences(owner, ownerPhotoId), 200)
                        .get("sentences"))
                .hasSize(10);
        expectJson(PhotoViewRequests.image(owner, ownerPhotoId), 200);
        expectJson(DraftRequests.put(me, mySessionId, myPhotoId, DraftRequests.selections(range(1, 1))), 200);
    }
}
