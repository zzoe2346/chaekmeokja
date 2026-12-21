package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * CAP-01 사용자는 찍은 페이지를 저장한다, 남의 세션에는 닿지 않는다. {@code POST /sessions/{sessionId}/photos}.
 */
class Cap01RegisterPhotoTest extends AcceptanceTest {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "CAP-01 V1 열린 세션에 등록하면 → 201, 응답 모양, photo.status registered, expiresAt = 지금 + 10분, 세션 photoCount 1, 받은 uploadUrl로 byteSize 그대로 PUT → 성공")
    void registerPhotoOnOpenSession() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);

        JsonNode registered = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(4, 812345)), 201);

        assertThat(keys(registered))
                .containsExactlyInAnyOrder("photoId", "uploadUrl", "uploadHeaders", "expiresAt", "photo");
        String photoId = registered.get("photoId").asString();
        assertThat(photoId).startsWith("ph_");
        assertThat(registered.get("uploadUrl").asString()).isNotBlank();
        assertThat(registered.get("uploadHeaders").get("Content-Type").asString())
                .isEqualTo("image/jpeg");
        assertThat(registered.get("expiresAt").asString()).isEqualTo("2026-11-02T00:10:00Z");
        JsonNode photo = registered.get("photo");
        assertThat(keys(photo)).containsExactlyInAnyOrder("photoId", "sessionId", "shotOrder", "pageNumber", "status");
        assertThat(photo.get("photoId").asString()).isEqualTo(photoId);
        assertThat(photo.get("sessionId").asString()).isEqualTo(sessionId);
        assertThat(photo.get("shotOrder").asInt()).isEqualTo(4);
        assertThat(photo.get("pageNumber").asInt()).isEqualTo(158);
        assertThat(photo.get("status").asString()).isEqualTo("registered");

        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);

        assertThat(PhotoRequests.upload(registered, new byte[812345])).isEqualTo(200);
    }

    @Test
    @DisplayName("CAP-01 V3 byteSize 8MB → 201 / 8MB + 1 → 413 PHOTO_TOO_LARGE")
    void photoSizeLimit() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);

        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, 8L * 1024 * 1024)), 201);

        expectError(
                PhotoRequests.register(user, sessionId, PhotoRequests.body(2, 8L * 1024 * 1024 + 1)),
                413,
                "PHOTO_TOO_LARGE");
    }

    @Test
    @DisplayName(
            "CAP-01 V4 키 없음·UUID 아님, shotOrder 0, contentType image/png, blurScore 1.5, clientOcr 256KB 초과 → 각각 422 VALIDATION_FAILED, 사진 행 없음 / clientOcr 작은 객체 → 201, 그대로 저장")
    void invalidRegistrationsAreRejected() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);

        expectError(
                PhotoRequests.registerWithoutKey(user, sessionId, PhotoRequests.body(1, 812345)),
                422,
                "VALIDATION_FAILED");
        assertThat(rows.countOfUser(user.id())).isZero();

        expectError(
                PhotoRequests.register(user, sessionId, "not-a-uuid", PhotoRequests.body(1, 812345)),
                422,
                "VALIDATION_FAILED");
        assertThat(rows.countOfUser(user.id())).isZero();

        expectError(PhotoRequests.register(user, sessionId, PhotoRequests.body(0, 812345)), 422, "VALIDATION_FAILED");
        assertThat(rows.countOfUser(user.id())).isZero();

        Map<String, Object> png = PhotoRequests.body(1, 812345);
        png.put("contentType", "image/png");
        expectError(PhotoRequests.register(user, sessionId, png), 422, "VALIDATION_FAILED");
        assertThat(rows.countOfUser(user.id())).isZero();

        Map<String, Object> blurry = PhotoRequests.body(1, 812345);
        blurry.put("blurScore", 1.5);
        expectError(PhotoRequests.register(user, sessionId, blurry), 422, "VALIDATION_FAILED");
        assertThat(rows.countOfUser(user.id())).isZero();

        // 256KB = 256 * 1024 바이트. 본문 문자열만으로 직렬화 길이가 이를 넘는다
        Map<String, Object> tooLargeOcr = PhotoRequests.body(1, 812345);
        tooLargeOcr.put("clientOcr", Map.of("text", "a".repeat(256 * 1024)));
        expectError(PhotoRequests.register(user, sessionId, tooLargeOcr), 422, "VALIDATION_FAILED");
        assertThat(rows.countOfUser(user.id())).isZero();

        // 기기 OCR version 1 모양
        Map<String, Object> clientOcr = Map.of(
                "version",
                1,
                "engine",
                "apple-vision",
                "imageWidth",
                1536,
                "imageHeight",
                2048,
                "lines",
                List.of(Map.of(
                        "text",
                        "밑줄 친 문장",
                        "confidence",
                        0.91,
                        "box",
                        Map.of("x", 0.1, "y", 0.2, "w", 0.5, "h", 0.03),
                        "words",
                        List.of(
                                Map.of("text", "밑줄", "box", Map.of("x", 0.1, "y", 0.2, "w", 0.12, "h", 0.03)),
                                Map.of("text", "친", "box", Map.of("x", 0.24, "y", 0.2, "w", 0.06, "h", 0.03)),
                                Map.of("text", "문장", "box", Map.of("x", 0.32, "y", 0.2, "w", 0.12, "h", 0.03))))));
        Map<String, Object> withOcr = PhotoRequests.body(1, 812345);
        withOcr.put("clientOcr", clientOcr);
        JsonNode registered = expectJson(PhotoRequests.register(user, sessionId, withOcr), 201);

        assertThat(rows.countOfUser(user.id())).isEqualTo(1);
        assertThat(rows.clientOcr(registered.get("photoId").asString())).isEqualTo(JSON.valueToTree(clientOcr));
    }

    @Test
    @DisplayName("CAP-01 V31 남의 세션에 등록하면 → 404 NOT_FOUND, 그 세션 photoCount 그대로 / 내 세션 → 201")
    void cannotRegisterOnOtherUsersSession() {
        TestUser owner = signUp();
        TestUser stranger = signUp();
        String sessionId = SessionRequests.startWithNewBook(owner);
        PhotoRows rows = new PhotoRows(dataSource);

        expectError(PhotoRequests.register(stranger, sessionId, PhotoRequests.body(1, 812345)), 404, "NOT_FOUND");

        assertThat(SessionRequests.photoCount(owner, sessionId)).isZero();
        assertThat(rows.countOfUser(stranger.id())).isZero();

        expectJson(PhotoRequests.register(owner, sessionId, PhotoRequests.body(1, 812345)), 201);
        assertThat(SessionRequests.photoCount(owner, sessionId)).isEqualTo(1);
    }

    private static List<String> keys(JsonNode node) {
        return node.properties().stream().map(Map.Entry::getKey).toList();
    }
}
