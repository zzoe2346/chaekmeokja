package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * SES-02 사용자는 읽는 중에 사진 수와 읽은 시간을 본다. {@code GET /sessions/{sessionId}}.
 */
class Ses02GetSessionTest extends AcceptanceTest {

    @Test
    @DisplayName("SES-02 V6 열린 세션을 조회하면 → 200, status open, startedAt 시작 시각, photoCount 0, readSeconds null")
    void openSession() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "읽는 중");
        String sessionId = SessionRequests.startId(user, bookId);
        clock().advance(Duration.ofMinutes(10));

        JsonNode session = expectJson(SessionRequests.get(user, sessionId), 200);

        assertThat(session.get("id").asString()).isEqualTo(sessionId);
        assertThat(session.get("bookId").asString()).isEqualTo(bookId);
        assertThat(session.get("status").asString()).isEqualTo("open");
        assertThat(session.get("startedAt").asString()).isEqualTo("2026-11-02T00:00:00Z");
        assertThat(session.get("endedAt").isNull()).isTrue();
        assertThat(session.get("endedReason").isNull()).isTrue();
        assertThat(session.get("photoCount").asInt()).isZero();
        assertThat(session.get("readSeconds").isNull()).isTrue();
    }

    @Test
    @DisplayName("SES-02 V22 남의 세션을 조회하면 → 404 NOT_FOUND, 그 세션은 주인에게 open 그대로 / 없는 세션 ID → 404 NOT_FOUND")
    void otherUsersSession() {
        TestUser owner = signUp();
        String sessionId = SessionRequests.startId(owner, BookRequests.addId(owner, "주인의 책"));
        TestUser stranger = signUp();

        expectHiddenFromOtherUser(
                stranger, c -> c.get().uri("/sessions/{sessionId}", sessionId).exchange());

        JsonNode session = expectJson(SessionRequests.get(owner, sessionId), 200);
        assertThat(session.get("status").asString()).isEqualTo("open");
        assertThat(session.get("endedAt").isNull()).isTrue();
        expectError(SessionRequests.get(owner, "se_00000000000000000000"), 404, "NOT_FOUND");
        expectError(SessionRequests.get(owner, "not-a-session"), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("SES-02 V23 GET /sessions/{id}에 토큰이 없으면 → 401 UNAUTHORIZED")
    void loginRequired() {
        TestUser owner = signUp();
        String sessionId = SessionRequests.startId(owner, BookRequests.addId(owner, "로그인 확인"));

        expectLoginRequired(
                api(), c -> c.get().uri("/sessions/{sessionId}", sessionId).exchange());
    }
}
