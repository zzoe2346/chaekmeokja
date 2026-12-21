package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.HashMap;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * CAP-06 사용자는 사진의 쪽수를 고친다. {@code PATCH /photos/{photoId}}가 쪽수를 바꾸거나 지운다.
 * <p>
 * 사진 하나를 읽는 API가 이 단위에 없어 저장된 쪽수는 {@link PhotoRows#pageNumber}로 DB에서 본다.
 */
class Cap06PageNumberTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "CAP-06 V23 pageNumber 200 → 200, 바뀜 / null → 지워짐 / 본문에 pageNumber 없음 → 그대로 / 0·10000·문자 → 422 VALIDATION_FAILED")
    void patchPageNumber() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);
        // 등록 본문의 pageNumber는 158
        JsonNode registered =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201);
        String photoId = registered.get("photoId").asString();
        assertThat(rows.pageNumber(photoId)).isEqualTo(158);

        // 200으로 바꾼다
        JsonNode changed = expectJson(PhotoRequests.patch(user, photoId, Map.of("pageNumber", 200)), 200);
        assertThat(changed.get("photoId").asString()).isEqualTo(photoId);
        assertThat(changed.get("pageNumber").asInt()).isEqualTo(200);
        assertThat(rows.pageNumber(photoId)).isEqualTo(200);

        // 본문에 pageNumber가 없으면 그대로
        JsonNode untouched = expectJson(PhotoRequests.patch(user, photoId, Map.of()), 200);
        assertThat(untouched.get("pageNumber").asInt()).isEqualTo(200);
        assertThat(rows.pageNumber(photoId)).isEqualTo(200);

        // 범위 밖이거나 숫자가 아니면 422, 쪽수는 그대로
        expectError(PhotoRequests.patch(user, photoId, Map.of("pageNumber", 0)), 422, "VALIDATION_FAILED");
        expectError(PhotoRequests.patch(user, photoId, Map.of("pageNumber", 10000)), 422, "VALIDATION_FAILED");
        expectError(PhotoRequests.patch(user, photoId, Map.of("pageNumber", "이백")), 422, "VALIDATION_FAILED");
        assertThat(rows.pageNumber(photoId)).isEqualTo(200);

        // 대조: 범위 끝(1, 9999)은 받는다
        assertThat(expectJson(PhotoRequests.patch(user, photoId, Map.of("pageNumber", 9999)), 200)
                        .get("pageNumber")
                        .asInt())
                .isEqualTo(9999);
        assertThat(expectJson(PhotoRequests.patch(user, photoId, Map.of("pageNumber", 1)), 200)
                        .get("pageNumber")
                        .asInt())
                .isEqualTo(1);
        assertThat(rows.pageNumber(photoId)).isEqualTo(1);

        // null이면 지운다
        Map<String, Object> clear = new HashMap<>();
        clear.put("pageNumber", null);
        JsonNode cleared = expectJson(PhotoRequests.patch(user, photoId, clear), 200);
        assertThat(cleared.has("pageNumber")).as("pageNumber 칸은 있다").isTrue();
        assertThat(cleared.get("pageNumber").isNull()).isTrue();
        assertThat(rows.pageNumber(photoId)).isNull();

        // 지운 뒤 pageNumber 없는 본문도 그대로(지워진 채)
        JsonNode stillCleared = expectJson(PhotoRequests.patch(user, photoId, Map.of()), 200);
        assertThat(stillCleared.get("pageNumber").isNull()).isTrue();
        assertThat(rows.pageNumber(photoId)).isNull();
    }
}
