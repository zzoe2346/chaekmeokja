package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 남의 사진에는 닿지 않고, 사진 API는 로그인해야 쓴다( 권한·로그인 필요).
 * <p>
 * 사진 하나를 읽는 API가 이 단위에 없어 상태·쪽수는 {@link PhotoRows}로 DB에서 본다.
 */
class Cap06PhotoAccessTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "CAP-06 V32 남의 사진에 uploaded·PATCH → 404 NOT_FOUND, 상태·쪽수 그대로 / 없는 사진 ID → 404 / 주인은 PATCH 200, uploaded 202")
    void otherUsersPhotoIsNotFound() {
        TestUser owner = signUp();
        TestUser stranger = signUp();
        String sessionId = SessionRequests.startWithNewBook(owner);
        PhotoRows rows = new PhotoRows(dataSource);
        // 저장소에 올려 두어, 주인 확인이 없으면 uploaded가 queued로 바꿀 수 있는 사진
        String photoId = registerAndUpload(owner, sessionId);

        expectError(PhotoRequests.uploaded(stranger, photoId), 404, "NOT_FOUND");
        expectError(PhotoRequests.patch(stranger, photoId, Map.of("pageNumber", 200)), 404, "NOT_FOUND");

        assertThat(rows.status(photoId)).isEqualTo("registered");
        assertThat(rows.pageNumber(photoId)).isEqualTo(158);
        assertThat(rows.jobsOfPhoto(photoId)).isEmpty();

        // 없는 사진 ID
        String missingId = "ph_" + UUID.randomUUID().toString().replace("-", "");
        expectError(PhotoRequests.uploaded(owner, missingId), 404, "NOT_FOUND");
        expectError(PhotoRequests.patch(owner, missingId, Map.of("pageNumber", 200)), 404, "NOT_FOUND");

        // 대조: 주인은 같은 요청이 된다
        JsonNode patched = expectJson(PhotoRequests.patch(owner, photoId, Map.of("pageNumber", 200)), 200);
        assertThat(patched.get("pageNumber").asInt()).isEqualTo(200);
        assertThat(rows.pageNumber(photoId)).isEqualTo(200);

        JsonNode queued = expectJson(PhotoRequests.uploaded(owner, photoId), 202);
        assertThat(queued.get("status").asString()).isEqualTo("queued");
        assertThat(rows.status(photoId)).isEqualTo("queued");
    }

    @Test
    @DisplayName("CAP-06 V33 사진 등록·uploaded·PATCH 모두 토큰 없음 → 401 UNAUTHORIZED / 토큰 있으면 등록 201, uploaded 202, PATCH 200")
    void photoApisRequireLogin() {
        TestUser owner = signUp();
        String sessionId = SessionRequests.startWithNewBook(owner);
        PhotoRows rows = new PhotoRows(dataSource);
        String photoId = registerAndUpload(owner, sessionId);

        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/sessions/{sessionId}/photos", sessionId)
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(PhotoRequests.body(2, BYTE_SIZE))
                        .exchange());
        expectLoginRequired(
                api(), c -> c.post().uri("/photos/{photoId}/uploaded", photoId).exchange());
        expectLoginRequired(api(), c -> PhotoRequests.patch(c, photoId, Map.of("pageNumber", 200)));

        // 토큰 없는 요청은 아무것도 바꾸지 않았다
        assertThat(rows.countOfSession(sessionId)).isEqualTo(1);
        assertThat(rows.status(photoId)).isEqualTo("registered");
        assertThat(rows.pageNumber(photoId)).isEqualTo(158);

        // 대조: 토큰이 있으면 같은 요청이 된다
        expectJson(PhotoRequests.register(owner, sessionId, PhotoRequests.body(2, BYTE_SIZE)), 201);
        assertThat(expectJson(PhotoRequests.uploaded(owner, photoId), 202)
                        .get("status")
                        .asString())
                .isEqualTo("queued");
        assertThat(expectJson(PhotoRequests.patch(owner, photoId, Map.of("pageNumber", 200)), 200)
                        .get("pageNumber")
                        .asInt())
                .isEqualTo(200);
    }

    /** 사진을 등록(pageNumber 158)하고 byteSize 그대로 저장소에 올린 뒤 사진 ID(ph_…)를 돌려준다 */
    private static String registerAndUpload(TestUser user, String sessionId) {
        JsonNode registered =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201);
        assertThat(PhotoRequests.upload(registered, new byte[(int) BYTE_SIZE]))
                .as("저장소 PUT")
                .isEqualTo(200);
        return registered.get("photoId").asString();
    }
}
