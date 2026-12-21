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

/**
 * P-CAP-04 세션당 사진은 50장까지(설정 {@code max-photos-per-session} 기본 50).
 * <p>
 * 준비 사진은 API로 서로 다른 키와 서로 다른 {@code shotOrder}로 등록한다(업로드는 하지 않는다. 아직 안 올라간
 * {@code registered}도 센다). 동시 요청은 {@link Concurrently}로 보낸다. 사진 등록은 사용자 토큰 잠금을 쓰지 않아
 * {@code UserTokenQueue}가 맞지 않는다.
 */
class PCap04PhotoLimitTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("P-CAP-04 V12 50장 있는 세션에 51번째 → 409 PHOTO_LIMIT_REACHED, photoCount 50 / 49장에서 → 201")
    void fiftyFirstPhotoIsRejected() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);
        registerPhotos(user, sessionId, 49);

        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(50, 812345)), 201);
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(50);

        expectError(
                PhotoRequests.register(user, sessionId, PhotoRequests.body(51, 812345)), 409, "PHOTO_LIMIT_REACHED");
        assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(50);
        assertThat(rows.countOfSession(sessionId)).isEqualTo(50);
    }

    @Test
    @DisplayName("P-CAP-04 V14 49장 있는 세션에 서로 다른 키로 동시에 다섯 장 × 10회 → 201 하나, 409 넷, 살아 있는 사진 50")
    void concurrentRegistrationsStopAtFifty() {
        PhotoRows rows = new PhotoRows(dataSource);
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            String sessionId = SessionRequests.startWithNewBook(user);
            registerPhotos(user, sessionId, 49);

            // 서로 다른 shotOrder(50~54)라 같은 자리 409(INVALID_STATE)와 섞이지 않는다
            List<ApiResponse> responses = Concurrently.run(
                    5,
                    i -> ApiResponse.of(PhotoRequests.register(user, sessionId, PhotoRequests.body(50 + i, 812345))));

            List<Integer> statuses = responses.stream().map(ApiResponse::status).toList();
            assertThat(statuses).as("round %d", round).containsExactlyInAnyOrder(201, 409, 409, 409, 409);
            List<String> conflictCodes = responses.stream()
                    .filter(r -> r.status() == 409)
                    .map(r -> r.body().get("code").asString())
                    .toList();
            assertThat(conflictCodes).as("round %d", round).containsOnly("PHOTO_LIMIT_REACHED");
            assertThat(rows.liveCountOfSession(sessionId)).as("round %d", round).isEqualTo(50);
            assertThat(SessionRequests.photoCount(user, sessionId))
                    .as("round %d", round)
                    .isEqualTo(50);
        }
    }

    /** 서로 다른 키와 shotOrder 1..count로 사진을 등록한다(준비) */
    private static void registerPhotos(TestUser user, String sessionId, int count) {
        for (int shotOrder = 1; shotOrder <= count; shotOrder++) {
            expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(shotOrder, 812345)), 201);
        }
    }
}
