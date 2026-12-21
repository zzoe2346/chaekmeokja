package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * P-CAP-04 다시 찍기로 바뀐 사진은 세지 않는다(설정 {@code max-photos-per-session} 기본 50).
 * <p>
 * 준비 사진은 API로 서로 다른 키와 {@code shotOrder}로 등록한다(업로드는 하지 않는다).
 */
class PCap04RetakeLimitTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("P-CAP-04 V13 50장 중 하나를 다시 찍기 → 201, photoCount 50 / 51번째 새 사진 → 409 PHOTO_LIMIT_REACHED")
    void retakeAtFiftyIsNotCounted() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);
        List<String> photoIds = new ArrayList<>();
        for (int shotOrder = 1; shotOrder <= 50; shotOrder++) {
            photoIds.add(
                    expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(shotOrder, BYTE_SIZE)), 201)
                            .get("photoId")
                            .asString());
        }
        String oldId = photoIds.get(6); // shotOrder 7

        expectJson(PhotoRequests.register(user, sessionId, RetakeRequests.body(7, BYTE_SIZE, oldId)), 201);

        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(50);
        assertThat(LibraryRequests.library(user)
                        .get("openSession")
                        .get("photoCount")
                        .asInt())
                .isEqualTo(50);
        assertThat(rows.status(oldId)).isEqualTo("replaced");
        assertThat(rows.liveCountOfSession(sessionId)).isEqualTo(50);

        // 대조: 다시 찍기가 아닌 새 사진은 51번째라 막힌다
        expectError(
                PhotoRequests.register(user, sessionId, PhotoRequests.body(51, BYTE_SIZE)), 409, "PHOTO_LIMIT_REACHED");
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(50);
        assertThat(rows.liveCountOfSession(sessionId)).isEqualTo(50);
    }
}
