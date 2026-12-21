package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * SES-03 사진이 있는 세션은 끝나면 되짚어 보기({@code reviewing})로 간다.
 * 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)에 시작한다.
 * <p>
 * 동시 요청은 {@link Concurrently}로 보낸다. 사진 등록은 사용자 토큰 잠금을 쓰지 않아 {@code UserTokenQueue}가 맞지 않는다.
 */
class Ses03EndReviewingTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "SES-03 V25 사진 2장 있는 열린 세션 끝 → 200, reviewing, endedReason user, photoCount 2 / 0장 → done. 다시 끝 → 같은 값")
    void endWithPhotosGoesToReviewing() {
        TestUser withPhotos = signUp();
        String photoSession = SessionRequests.startWithNewBook(withPhotos);
        expectJson(PhotoRequests.register(withPhotos, photoSession, PhotoRequests.body(1, 812345)), 201);
        expectJson(PhotoRequests.register(withPhotos, photoSession, PhotoRequests.body(2, 812345)), 201);
        TestUser withoutPhotos = signUp();
        String emptySession = SessionRequests.startWithNewBook(withoutPhotos);
        clock().advance(Duration.ofMinutes(20));

        JsonNode reviewing = expectJson(SessionRequests.end(withPhotos, photoSession), 200);
        assertThat(reviewing.get("status").asString()).isEqualTo("reviewing");
        assertThat(reviewing.get("endedReason").asString()).isEqualTo("user");
        assertThat(reviewing.get("photoCount").asInt()).isEqualTo(2);
        assertThat(reviewing.get("endedAt").asString()).isEqualTo("2026-11-02T00:20:00Z");
        assertThat(reviewing.get("readSeconds").asLong()).isEqualTo(1200);

        JsonNode done = expectJson(SessionRequests.end(withoutPhotos, emptySession), 200);
        assertThat(done.get("status").asString()).isEqualTo("done");
        assertThat(done.get("endedReason").asString()).isEqualTo("user");
        assertThat(done.get("photoCount").asInt()).isZero();

        // 다시 끝은 나중에 와도 처음 값 그대로다
        clock().advance(Duration.ofMinutes(5));

        JsonNode reviewingAgain = expectJson(SessionRequests.end(withPhotos, photoSession), 200);
        assertThat(reviewingAgain.get("status").asString()).isEqualTo("reviewing");
        assertThat(reviewingAgain.get("endedReason").asString()).isEqualTo("user");
        assertThat(reviewingAgain.get("photoCount").asInt()).isEqualTo(2);
        assertThat(reviewingAgain.get("endedAt").asString()).isEqualTo("2026-11-02T00:20:00Z");
        assertThat(reviewingAgain.get("readSeconds").asLong()).isEqualTo(1200);

        JsonNode doneAgain = expectJson(SessionRequests.end(withoutPhotos, emptySession), 200);
        assertThat(doneAgain.get("status").asString()).isEqualTo("done");
        assertThat(doneAgain.get("endedReason").asString()).isEqualTo("user");
        assertThat(doneAgain.get("photoCount").asInt()).isZero();
        assertThat(doneAgain.get("endedAt").asString())
                .isEqualTo(done.get("endedAt").asString());
        assertThat(doneAgain.get("readSeconds").asLong())
                .isEqualTo(done.get("readSeconds").asLong());
    }

    @Test
    @DisplayName("SES-03 V28 열린 세션 끝과 사진 등록을 동시에 × 10회 → 매번 reviewing이거나 사진이 등록되지 않고 done. done이면서 사진이 있는 세션은 없다")
    void concurrentEndAndRegisterNeverLeavesDoneWithPhotos() {
        PhotoRows rows = new PhotoRows(dataSource);
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            String sessionId = SessionRequests.startWithNewBook(user);

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(SessionRequests.end(user, sessionId))
                            : ApiResponse.of(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, 812345))));

            assertThat(responses.get(0).status()).as("round %d end", round).isEqualTo(200);
            JsonNode session = expectJson(SessionRequests.get(user, sessionId), 200);
            String status = session.get("status").asString();
            long photoRows = rows.countOfSession(sessionId);
            int registerStatus = responses.get(1).status();

            assertThat(status).as("round %d", round).isIn("reviewing", "done");
            if (status.equals("done")) {
                assertThat(photoRows).as("round %d done이면 사진 행 없음", round).isZero();
                assertThat(session.get("photoCount").asInt())
                        .as("round %d", round)
                        .isZero();
                assertThat(registerStatus).as("round %d done이면 등록되지 않음", round).isNotEqualTo(201);
            } else {
                assertThat(registerStatus).as("round %d", round).isEqualTo(201);
                assertThat(photoRows).as("round %d", round).isEqualTo(1);
                assertThat(session.get("photoCount").asInt())
                        .as("round %d", round)
                        .isEqualTo(1);
            }
        }
    }
}
