package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.net.http.HttpResponse;
import java.time.Duration;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * REV-07 원본 사진을 크게 본다: {@code GET /photos/{photoId}/image}가 원본 GET 서명 주소를 {@code photo-view-url-ttl}(5분)로
 * 준다. {@code registered}·{@code replaced}는
 * {@code 409 INVALID_STATE}.
 * <p>
 * 받은 주소가 올린 파일을 주는지는 API로 볼 수 없어, 실제 저장소(테스트 SeaweedFS)에 올린 바이트와 받은 주소로 직접 GET한 바이트를
 * 비교한다({@link PhotoViewRequests}). {@code expiresAt}은 테스트 시계 기준이다.
 */
class Rev07PhotoImageTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "REV-07 V11 올린 사진 → 200, expiresAt = 지금 + 5분, 받은 주소로 GET하면 올린 파일 / registered·replaced 사진 → 각각 409 INVALID_STATE")
    void signedUrlServesUploadedFile() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);

        // 올린 사진
        JsonNode uploadedPhoto = PhotoViewRequests.register(user, sessionId, 1, null);
        String uploadedId = uploadedPhoto.get("photoId").asString();
        byte[] content = PhotoViewRequests.photoBytes(1);
        assertThat(PhotoViewRequests.upload(uploadedPhoto, content))
                .as("저장소 PUT")
                .isEqualTo(200);
        PhotoViewRequests.uploaded(user, uploadedId);

        // replaced 사진: 올린 뒤 다시 찍는다. 다시 찍은 새 사진은 아직 올리지 않아 registered다
        JsonNode oldPhoto = PhotoViewRequests.register(user, sessionId, 2, null);
        String replacedId = oldPhoto.get("photoId").asString();
        assertThat(PhotoViewRequests.upload(oldPhoto, PhotoViewRequests.photoBytes(2)))
                .as("저장소 PUT")
                .isEqualTo(200);
        PhotoViewRequests.uploaded(user, replacedId);
        String registeredId = PhotoViewRequests.register(user, sessionId, 2, replacedId)
                .get("photoId")
                .asString();

        // 지금이 처음 시각과 달라야 expiresAt이 "지금" 기준인지 보인다
        clock().advance(Duration.ofMinutes(30));

        JsonNode image = expectJson(PhotoViewRequests.image(user, uploadedId), 200);

        assertThat(image.get("expiresAt").asString()).isEqualTo("2026-11-02T00:35:00Z");
        HttpResponse<byte[]> file = PhotoViewRequests.download(image.get("url").asString());
        assertThat(file.statusCode()).as("저장소 GET").isEqualTo(200);
        assertThat(file.body()).isEqualTo(content);

        expectError(PhotoViewRequests.image(user, registeredId), 409, "INVALID_STATE");
        expectError(PhotoViewRequests.image(user, replacedId), 409, "INVALID_STATE");
    }
}
