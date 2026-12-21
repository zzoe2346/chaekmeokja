package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 되짚어 보기를 마친 세션은 사진을 더 받지 않는다(
 * {@code Sessions.addPhoto}, 세션 {@code done}의 두 가지). 사진 없이 끝난 {@code done}은 그대로 받고,
 * 같은 키 재등록은 세션 검사보다 먼저라 200이다.
 */
class Cap05ClosedSessionPhotoTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "CAP-05 V41 마친 세션에 새 사진 등록 → 409 SESSION_CLOSED, photoCount 그대로 / 사진 없이 끝난 done 세션 → 201 / 마치기 전에 등록했던 키로 다시 → 200 같은 사진")
    void completedSessionTakesNoPhoto() {
        TestUser user = signUp();
        String key = UUID.randomUUID().toString();

        String closedId = MoreSessions.startSession(user, "마쳐서 닫힌 책");
        String photoId = expectJson(KeyedPhotoRequests.register(user, closedId, key, 1), 201)
                .get("photoId")
                .asString();
        ReviewSetup.endSession(user, closedId);
        new WorkerResults(dataSource).standardPhoto(photoId);
        expectJson(CompleteRequests.complete(user, closedId), 200);

        // 마친 세션에 새 사진
        expectError(
                KeyedPhotoRequests.register(user, closedId, UUID.randomUUID().toString(), 2), 409, "SESSION_CLOSED");
        assertThat(photoCount(user, closedId)).isEqualTo(1);

        // 마치기 전에 등록했던 키, 같은 본문으로 다시
        JsonNode again = expectJson(KeyedPhotoRequests.register(user, closedId, key, 1), 200);
        assertThat(again.get("photoId").asString()).isEqualTo(photoId);
        assertThat(photoCount(user, closedId)).isEqualTo(1);

        // 대조: 사진 없이 끝난 done 세션은 받는다
        String emptyId = MoreSessions.startSession(user, "사진 없이 끝낸 책");
        assertThat(ReviewSetup.endSession(user, emptyId).get("status").asString())
                .isEqualTo("done");
        expectJson(KeyedPhotoRequests.register(user, emptyId, UUID.randomUUID().toString(), 1), 201);
        assertThat(photoCount(user, emptyId)).isEqualTo(1);
    }

    private static int photoCount(TestUser user, String sessionId) {
        return expectJson(KeyedPhotoRequests.session(user, sessionId), 200)
                .get("photoCount")
                .asInt();
    }
}
