package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.photocapture.PhotoRows.JobRow;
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
 * CAP-04 사진은 뒤에서 올라간다. 받은 주소로 저장소에 올린 뒤 {@code POST /photos/{photoId}/uploaded}를 부르면
 * {@code queued}이고 분석 작업 하나가 큐에 있다.
 * <p>
 * 작업 행은 큐를 읽는 API가 없어 {@link PhotoRows#jobsOfPhoto}로 DB에서 본다. 동시 요청은 {@link Concurrently}로 보낸다
 * (완료 통보는 사용자 토큰 잠금을 쓰지 않는다).
 */
class Cap04UploadedTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    private static final JobRow QUEUED_ANALYZE = new JobRow("analyze_photo", "queued", 0);

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "CAP-04 V2 받은 주소로 byteSize와 다른 크기를 PUT하면(저장소가 거절하든 받든) uploaded → 409 UPLOAD_NOT_FOUND, 작업 없음 / 같은 크기 → 202")
    void uploadWithDifferentSizeIsNotFound() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);

        JsonNode wrongSize = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201);
        String wrongSizeId = wrongSize.get("photoId").asString();
        // 저장소가 서명한 길이와 달라 거절하든, 받아 두든 상관없다. 결과는 보지 않는다
        PhotoRequests.upload(wrongSize, new byte[(int) BYTE_SIZE - 1]);

        expectError(PhotoRequests.uploaded(user, wrongSizeId), 409, "UPLOAD_NOT_FOUND");
        assertThat(rows.jobsOfPhoto(wrongSizeId)).isEmpty();

        // 대조: 같은 세션의 다른 사진을 byteSize 그대로 올리면 받는다
        JsonNode rightSize = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(2, BYTE_SIZE)), 201);
        PhotoRequests.upload(rightSize, new byte[(int) BYTE_SIZE]);

        expectJson(PhotoRequests.uploaded(user, rightSize.get("photoId").asString()), 202);
    }

    @Test
    @DisplayName(
            "CAP-04 V20 올린 뒤 uploaded → 202, status queued, analyze_photo 작업 1개(queued, attempts 0) / 올리지 않고 → 409 UPLOAD_NOT_FOUND, registered 그대로, 작업 없음")
    void uploadedQueuesOneAnalyzeJob() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);

        JsonNode notUploaded =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201);
        String notUploadedId = notUploaded.get("photoId").asString();

        expectError(PhotoRequests.uploaded(user, notUploadedId), 409, "UPLOAD_NOT_FOUND");
        assertThat(rows.status(notUploadedId)).isEqualTo("registered");
        assertThat(rows.jobsOfPhoto(notUploadedId)).isEmpty();

        JsonNode registered =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(2, BYTE_SIZE)), 201);
        String photoId = registered.get("photoId").asString();
        assertThat(PhotoRequests.upload(registered, new byte[(int) BYTE_SIZE])).isEqualTo(200);

        JsonNode photo = expectJson(PhotoRequests.uploaded(user, photoId), 202);

        assertThat(photo.get("photoId").asString()).isEqualTo(photoId);
        assertThat(photo.get("status").asString()).isEqualTo("queued");
        assertThat(rows.status(photoId)).isEqualTo("queued");
        assertThat(rows.jobsOfPhoto(photoId)).containsExactly(QUEUED_ANALYZE);
    }

    @Test
    @DisplayName("CAP-04 V21 uploaded 두 번 → 둘 다 202, 작업 1개")
    void uploadedTwiceMakesOneJob() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);
        String photoId = registerAndUpload(user, sessionId);

        JsonNode first = expectJson(PhotoRequests.uploaded(user, photoId), 202);
        JsonNode second = expectJson(PhotoRequests.uploaded(user, photoId), 202);

        assertThat(first.get("status").asString()).isEqualTo("queued");
        assertThat(second.get("status").asString()).isEqualTo("queued");
        assertThat(rows.jobsOfPhoto(photoId)).containsExactly(QUEUED_ANALYZE);
    }

    @Test
    @DisplayName("CAP-04 V21 uploaded 동시에 다섯 번 × 10회 → 모두 202, 작업 1개")
    void concurrentUploadedMakesOneJob() {
        PhotoRows rows = new PhotoRows(dataSource);
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            String sessionId = SessionRequests.startWithNewBook(user);
            String photoId = registerAndUpload(user, sessionId);

            List<ApiResponse> responses =
                    Concurrently.run(5, i -> ApiResponse.of(PhotoRequests.uploaded(user, photoId)));

            List<Integer> statuses = responses.stream().map(ApiResponse::status).toList();
            assertThat(statuses).as("round %d", round).containsExactly(202, 202, 202, 202, 202);
            assertThat(rows.jobsOfPhoto(photoId)).as("round %d", round).containsExactly(QUEUED_ANALYZE);
            assertThat(rows.status(photoId)).as("round %d", round).isEqualTo("queued");
        }
    }

    /** 사진을 등록하고 byteSize 그대로 저장소에 올린 뒤 사진 ID(ph_…)를 돌려준다 */
    private static String registerAndUpload(TestUser user, String sessionId) {
        JsonNode registered =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201);
        assertThat(PhotoRequests.upload(registered, new byte[(int) BYTE_SIZE]))
                .as("저장소 PUT")
                .isEqualTo(200);
        return registered.get("photoId").asString();
    }
}
