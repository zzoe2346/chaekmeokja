package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * CAP-05 네트워크가 끊겨도 사진을 잃지 않고 두 번 저장되지 않는다, P-CAP-03 같은 사진은 클라이언트 키로 하나.
 * <p>
 * 동시 요청은 {@link Concurrently}로 보낸다. 사진 등록은 사용자 토큰 잠금을 쓰지 않아 {@code UserTokenQueue}가 맞지 않는다.
 */
class Cap05SameKeyTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("CAP-05 V5 같은 키·같은 본문으로 다시 → 200, 같은 photoId, 다른 uploadUrl, photoCount 그대로 1, 사진 행 1개")
    void sameKeySameBodyReturnsSamePhoto() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);
        String key = UUID.randomUUID().toString();

        JsonNode first = expectJson(PhotoRequests.register(user, sessionId, key, PhotoRequests.body(1, 812345)), 201);
        // 다시 보내기는 나중에 일어난다. 시계가 멈춰 있으면 서명 시각이 같아 주소가 같을 수 있다
        clock().advance(Duration.ofMinutes(1));

        JsonNode again = expectJson(PhotoRequests.register(user, sessionId, key, PhotoRequests.body(1, 812345)), 200);

        assertThat(again.get("photoId").asString())
                .isEqualTo(first.get("photoId").asString());
        assertThat(again.get("uploadUrl").asString())
                .isNotEqualTo(first.get("uploadUrl").asString());
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);
        assertThat(rows.countOfUser(user.id())).isEqualTo(1);
    }

    @Test
    @DisplayName("CAP-05 V6 같은 키·다른 본문 → 422 IDEMPOTENCY_KEY_REUSED / 다른 사용자가 같은 키 → 201(별개)")
    void sameKeyDifferentBodyIsRejectedButOtherUserIsSeparate() {
        TestUser user = signUp();
        TestUser other = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        String otherSessionId = SessionRequests.startWithNewBook(other);
        PhotoRows rows = new PhotoRows(dataSource);
        String key = UUID.randomUUID().toString();

        JsonNode first = expectJson(PhotoRequests.register(user, sessionId, key, PhotoRequests.body(1, 812345)), 201);

        Map<String, Object> differentBody = PhotoRequests.body(1, 900000);
        expectError(PhotoRequests.register(user, sessionId, key, differentBody), 422, "IDEMPOTENCY_KEY_REUSED");
        assertThat(rows.countOfUser(user.id())).isEqualTo(1);
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);

        JsonNode othersPhoto =
                expectJson(PhotoRequests.register(other, otherSessionId, key, PhotoRequests.body(1, 812345)), 201);
        assertThat(othersPhoto.get("photoId").asString())
                .isNotEqualTo(first.get("photoId").asString());
        assertThat(othersPhoto.get("photo").get("sessionId").asString()).isEqualTo(otherSessionId);
        assertThat(rows.countOfUser(other.id())).isEqualTo(1);
        assertThat(rows.countOfUser(user.id())).isEqualTo(1);
        assertThat(SessionRequests.photoCount(other, otherSessionId)).isEqualTo(1);
    }

    @Test
    @DisplayName("CAP-05 V7 같은 키로 동시에 다섯 번 × 10회 → 201 하나와 200 넷, 모두 같은 photoId, 사진 행 1개, photoCount 1")
    void concurrentSameKeyMakesOnePhoto() {
        PhotoRows rows = new PhotoRows(dataSource);
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            String sessionId = SessionRequests.startWithNewBook(user);
            String key = UUID.randomUUID().toString();

            List<ApiResponse> responses = Concurrently.run(
                    5,
                    i -> ApiResponse.of(PhotoRequests.register(user, sessionId, key, PhotoRequests.body(1, 812345))));

            List<Integer> statuses = responses.stream().map(ApiResponse::status).toList();
            assertThat(statuses).as("round %d", round).containsExactlyInAnyOrder(201, 200, 200, 200, 200);
            List<String> photoIds = responses.stream()
                    .map(r -> r.body().get("photoId").asString())
                    .distinct()
                    .toList();
            assertThat(photoIds).as("round %d", round).hasSize(1);
            assertThat(rows.countOfUser(user.id())).as("round %d", round).isEqualTo(1);
            assertThat(SessionRequests.photoCount(user, sessionId))
                    .as("round %d", round)
                    .isEqualTo(1);
        }
    }

    @Test
    @DisplayName("CAP-05 V8 세션을 끝낸 뒤 같은 키로 다시 → 200, 같은 photoId")
    void sameKeyAfterSessionEnded() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        String key = UUID.randomUUID().toString();

        JsonNode first = expectJson(PhotoRequests.register(user, sessionId, key, PhotoRequests.body(1, 812345)), 201);
        // 끝낸 뒤 세션 상태는 단위 3(SES-03)이 바꾸므로 여기서 보지 않는다
        expectJson(SessionRequests.end(user, sessionId), 200);

        JsonNode again = expectJson(PhotoRequests.register(user, sessionId, key, PhotoRequests.body(1, 812345)), 200);

        assertThat(again.get("photoId").asString())
                .isEqualTo(first.get("photoId").asString());
    }
}
