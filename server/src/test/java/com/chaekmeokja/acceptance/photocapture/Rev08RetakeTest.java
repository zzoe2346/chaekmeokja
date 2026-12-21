package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-08 되짚어 보기에서 사진을 다시 찍는다. {@code replacesPhotoId}로 등록하면 새 사진이 같은 순서 자리에 들어가고
 * 이전 사진은 {@code replaced}가 된다.
 * <p>
 * 사진 상태·{@code replaced_by}·작업 행·{@code storage_deletions}는 읽는 API가 없어 DB로 본다. 동시 요청은
 * {@link Concurrently}로 보낸다(사진 등록은 사용자 토큰 잠금을 쓰지 않는다).
 */
class Rev08RetakeTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-08 V16 queued 사진을 다시 찍기 → 201, 새 사진 shotOrder가 이전 것, 이전 사진 replaced·replaced_by 새 사진, 이전 사진의 작업 행 없음, 이전 키가 storage_deletions에 있음")
    void retakeQueuedPhoto() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);
        RetakeRows retakes = new RetakeRows(dataSource);

        // 준비: shotOrder 4 사진을 올리고 uploaded로 queued(작업 행 있음)로 만든다
        JsonNode registered =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(4, BYTE_SIZE)), 201);
        String oldId = registered.get("photoId").asString();
        assertThat(PhotoRequests.upload(registered, new byte[(int) BYTE_SIZE]))
                .as("저장소 PUT")
                .isEqualTo(200);
        expectJson(PhotoRequests.uploaded(user, oldId), 202);
        assertThat(rows.status(oldId)).isEqualTo("queued");
        assertThat(rows.jobsOfPhoto(oldId)).hasSize(1);

        // 요청의 shotOrder(9)는 쓰지 않고 이전 사진의 4를 이어받는다
        JsonNode retake =
                expectJson(PhotoRequests.register(user, sessionId, RetakeRequests.body(9, BYTE_SIZE, oldId)), 201);
        String newId = retake.get("photoId").asString();

        assertThat(newId).isNotEqualTo(oldId);
        assertThat(retake.get("photo").get("shotOrder").asInt()).isEqualTo(4);
        assertThat(retake.get("photo").get("status").asString()).isEqualTo("registered");
        assertThat(retakes.shotOrder(newId)).isEqualTo(4);
        assertThat(retakes.liveCountAt(sessionId, 9)).isZero();

        assertThat(rows.status(oldId)).isEqualTo("replaced");
        assertThat(retakes.replacedBy(oldId)).isEqualTo(newId);
        assertThat(rows.jobsOfPhoto(oldId)).isEmpty();
        assertThat(retakes.deletionsOf("photos/" + oldId + ".jpg")).isEqualTo(1);

        // 다시 찍기는 세지 않는다
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);
        assertThat(LibraryRequests.library(user)
                        .get("openSession")
                        .get("photoCount")
                        .asInt())
                .isEqualTo(1);
        assertThat(rows.liveCountOfSession(sessionId)).isEqualTo(1);
        assertThat(rows.countOfSession(sessionId)).isEqualTo(2);
    }

    @Test
    @DisplayName("REV-08 V17 이미 replaced인 사진을 다시 찍기 → 409 INVALID_STATE, 사진 수 그대로 / 살아 있는 사진을 다시 찍기 → 201")
    void retakeReplacedPhotoIsRejected() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);

        String firstId = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201)
                .get("photoId")
                .asString();
        String secondId = expectJson(
                        PhotoRequests.register(user, sessionId, RetakeRequests.body(1, BYTE_SIZE, firstId)), 201)
                .get("photoId")
                .asString();
        assertThat(rows.status(firstId)).isEqualTo("replaced");

        expectError(
                PhotoRequests.register(user, sessionId, RetakeRequests.body(1, BYTE_SIZE, firstId)),
                409,
                "INVALID_STATE");
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);
        assertThat(rows.countOfSession(sessionId)).isEqualTo(2);
        assertThat(rows.liveCountOfSession(sessionId)).isEqualTo(1);
        assertThat(rows.status(secondId)).isEqualTo("registered");

        // 대조: 지금 살아 있는 사진은 다시 찍을 수 있다
        expectJson(PhotoRequests.register(user, sessionId, RetakeRequests.body(1, BYTE_SIZE, secondId)), 201);
        assertThat(rows.status(secondId)).isEqualTo("replaced");
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);
        assertThat(rows.countOfSession(sessionId)).isEqualTo(3);
        assertThat(rows.liveCountOfSession(sessionId)).isEqualTo(1);
    }

    @Test
    @DisplayName("REV-08 V18 같은 이전 사진을 서로 다른 키로 동시에 두 번 × 10회 → 201 하나, 409 INVALID_STATE 하나, 그 자리의 살아 있는 사진 1장")
    void concurrentRetakesOfSamePhoto() {
        PhotoRows rows = new PhotoRows(dataSource);
        RetakeRows retakes = new RetakeRows(dataSource);
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            String sessionId = SessionRequests.startWithNewBook(user);
            String oldId = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(3, BYTE_SIZE)), 201)
                    .get("photoId")
                    .asString();

            // PhotoRequests.register(user, sessionId, body)는 매번 새 Idempotency-Key를 쓴다
            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> ApiResponse.of(
                            PhotoRequests.register(user, sessionId, RetakeRequests.body(3, BYTE_SIZE, oldId))));

            List<Integer> statuses = responses.stream().map(ApiResponse::status).toList();
            assertThat(statuses).as("round %d", round).containsExactlyInAnyOrder(201, 409);
            List<String> conflictCodes = responses.stream()
                    .filter(r -> r.status() == 409)
                    .map(r -> r.body().get("code").asString())
                    .toList();
            assertThat(conflictCodes).as("round %d", round).containsExactly("INVALID_STATE");

            String winnerId = responses.stream()
                    .filter(r -> r.status() == 201)
                    .findFirst()
                    .orElseThrow()
                    .body()
                    .get("photoId")
                    .asString();
            assertThat(retakes.liveCountAt(sessionId, 3)).as("round %d", round).isEqualTo(1);
            assertThat(rows.liveCountOfSession(sessionId)).as("round %d", round).isEqualTo(1);
            assertThat(rows.status(oldId)).as("round %d", round).isEqualTo("replaced");
            assertThat(retakes.replacedBy(oldId)).as("round %d", round).isEqualTo(winnerId);
            assertThat(rows.countOfSession(sessionId)).as("round %d", round).isEqualTo(2);
            assertThat(SessionRequests.photoCount(user, sessionId))
                    .as("round %d", round)
                    .isEqualTo(1);
        }
    }

    @Test
    @DisplayName("REV-08 V19 다른 세션의 사진 ID로 replacesPhotoId → 404 NOT_FOUND / 같은 세션의 사진 ID → 201")
    void retakeWithPhotoOfOtherSessionIsNotFound() {
        TestUser user = signUp();
        PhotoRows rows = new PhotoRows(dataSource);

        // 준비: 같은 사용자의 첫 세션에 사진 1장을 두고 끝낸다(열린 세션은 하나뿐이라)
        String firstSessionId = SessionRequests.startWithNewBook(user);
        String otherSessionPhotoId = expectJson(
                        PhotoRequests.register(user, firstSessionId, PhotoRequests.body(1, BYTE_SIZE)), 201)
                .get("photoId")
                .asString();
        expectJson(SessionRequests.end(user, firstSessionId), 200);

        String sessionId = SessionRequests.startWithNewBook(user, "다시 찍을 다른 책");
        String ownPhotoId = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201)
                .get("photoId")
                .asString();

        expectError(
                PhotoRequests.register(user, sessionId, RetakeRequests.body(1, BYTE_SIZE, otherSessionPhotoId)),
                404,
                "NOT_FOUND");
        assertThat(rows.status(otherSessionPhotoId)).isEqualTo("registered");
        assertThat(rows.status(ownPhotoId)).isEqualTo("registered");
        assertThat(rows.countOfSession(sessionId)).isEqualTo(1);
        assertThat(rows.countOfSession(firstSessionId)).isEqualTo(1);
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);

        // 대조: 같은 세션의 사진이면 된다
        String newId = expectJson(
                        PhotoRequests.register(user, sessionId, RetakeRequests.body(1, BYTE_SIZE, ownPhotoId)), 201)
                .get("photoId")
                .asString();
        assertThat(rows.status(ownPhotoId)).isEqualTo("replaced");
        assertThat(new RetakeRows(dataSource).replacedBy(ownPhotoId)).isEqualTo(newId);
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);
    }
}
