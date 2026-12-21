package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * CAP-05 끝난 세션에 늦게 온 사진도 그 세션의 사진이 된다.
 * 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)에 시작한다.
 * 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로 그 뒤 요청은 {@code refreshed(user)}로 부른다.
 */
class Cap05LatePhotoTest extends AcceptanceTest {

    @Test
    @DisplayName("CAP-05 V9 사진 1장 있는 세션 끝 → reviewing. 그 뒤 새 사진 등록 → 201, reviewing 그대로, photoCount 2")
    void photoAfterReviewingKeepsReviewing() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, 812345)), 201);

        JsonNode ended = expectJson(SessionRequests.end(user, sessionId), 200);
        assertThat(ended.get("status").asString()).isEqualTo("reviewing");

        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(2, 812345)), 201);

        JsonNode session = expectJson(SessionRequests.get(user, sessionId), 200);
        assertThat(session.get("status").asString()).isEqualTo("reviewing");
        assertThat(session.get("photoCount").asInt()).isEqualTo(2);
    }

    @Test
    @DisplayName("CAP-05 V10 사진 0장으로 끝난 세션(done, user)에 등록 → 201, 세션 reviewing, endedAt·endedReason·readSeconds 그대로")
    void photoAfterDoneTurnsReviewing() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        clock().advance(Duration.ofMinutes(30));

        JsonNode ended = expectJson(SessionRequests.end(user, sessionId), 200);
        assertThat(ended.get("status").asString()).isEqualTo("done");
        assertThat(ended.get("endedReason").asString()).isEqualTo("user");
        assertThat(ended.get("endedAt").asString()).isEqualTo("2026-11-02T00:30:00Z");
        assertThat(ended.get("readSeconds").asLong()).isEqualTo(1800);

        // 사진은 끝낸 뒤 나중에 온다
        clock().advance(Duration.ofMinutes(10));
        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, 812345)), 201);

        JsonNode session = expectJson(SessionRequests.get(user, sessionId), 200);
        assertThat(session.get("status").asString()).isEqualTo("reviewing");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T00:30:00Z");
        assertThat(session.get("endedReason").asString()).isEqualTo("user");
        assertThat(session.get("readSeconds").asLong()).isEqualTo(1800);
        assertThat(session.get("photoCount").asInt()).isEqualTo(1);
    }

    @Test
    @DisplayName("CAP-05 V11 6시간 지난 열린 세션(사진 0장)에 등록 → 201, 세션 reviewing, endedReason auto, readSeconds 21600")
    void photoOnExpiredOpenSession() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);

        // 등록 전에 GET하지 않는다. 등록이 먼저 만료를 닫아야 한다
        clock().advance(Duration.ofHours(6).plusSeconds(1));
        user = refreshed(user);

        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, 812345)), 201);

        JsonNode session = expectJson(SessionRequests.get(user, sessionId), 200);
        assertThat(session.get("status").asString()).isEqualTo("reviewing");
        assertThat(session.get("endedReason").asString()).isEqualTo("auto");
        assertThat(session.get("readSeconds").asLong()).isEqualTo(21600);
    }
}
