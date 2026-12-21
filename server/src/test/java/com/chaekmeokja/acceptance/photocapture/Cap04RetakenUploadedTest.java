package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * CAP-04 다시 찍기로 {@code replaced}가 된 사진에는 업로드 완료를 받지 않는다. 상태와 작업 행은 읽는 API가 없어 DB로 본다.
 */
class Cap04RetakenUploadedTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("CAP-04 V22 replaced 사진에 uploaded → 409 INVALID_STATE, 작업 없음 / 새 사진은 202")
    void uploadedOnReplacedPhotoIsRejected() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);

        // 준비: 저장소에는 올렸지만 uploaded는 부르지 않은 사진(상태 확인이 없으면 queued가 될 수 있다)을 다시 찍는다
        JsonNode old = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201);
        String oldId = old.get("photoId").asString();
        assertThat(PhotoRequests.upload(old, new byte[(int) BYTE_SIZE]))
                .as("저장소 PUT")
                .isEqualTo(200);
        JsonNode retake =
                expectJson(PhotoRequests.register(user, sessionId, RetakeRequests.body(1, BYTE_SIZE, oldId)), 201);
        String newId = retake.get("photoId").asString();

        expectError(PhotoRequests.uploaded(user, oldId), 409, "INVALID_STATE");
        assertThat(rows.status(oldId)).isEqualTo("replaced");
        assertThat(rows.jobsOfPhoto(oldId)).isEmpty();

        // 대조: 새 사진은 올린 뒤 uploaded가 된다
        assertThat(PhotoRequests.upload(retake, new byte[(int) BYTE_SIZE]))
                .as("저장소 PUT")
                .isEqualTo(200);
        assertThat(expectJson(PhotoRequests.uploaded(user, newId), 202)
                        .get("status")
                        .asString())
                .isEqualTo("queued");
        assertThat(rows.jobsOfPhoto(newId)).hasSize(1);
    }
}
