package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * CAP-06 다시 찍기로 {@code replaced}가 된 사진의 쪽수는 고치지 않는다. 쪽수는 사진 하나를 읽는 API가 없어 DB로 본다.
 */
class Cap06RetakenPageNumberTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("CAP-06 V24 replaced 사진의 쪽수 고치기 → 409 INVALID_STATE, 쪽수 그대로 / 새 사진은 200")
    void patchOnReplacedPhotoIsRejected() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);

        String oldId = expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, BYTE_SIZE)), 201)
                .get("photoId")
                .asString();
        String newId = expectJson(
                        PhotoRequests.register(user, sessionId, RetakeRequests.body(1, BYTE_SIZE, oldId)), 201)
                .get("photoId")
                .asString();

        expectError(PhotoRequests.patch(user, oldId, Map.of("pageNumber", 200)), 409, "INVALID_STATE");
        assertThat(rows.pageNumber(oldId)).isEqualTo(158);
        assertThat(rows.status(oldId)).isEqualTo("replaced");

        // 대조: 새 사진은 고칠 수 있다
        assertThat(expectJson(PhotoRequests.patch(user, newId, Map.of("pageNumber", 200)), 200)
                        .get("pageNumber")
                        .asInt())
                .isEqualTo(200);
        assertThat(rows.pageNumber(newId)).isEqualTo(200);
    }
}
