package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * SES-03 사용자는 독서를 끝낸다. {@code POST /sessions/{sessionId}/end}.
 * 모든 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)에 시작하고, 시각은 6시간 안쪽에서만 움직인다.
 */
class Ses03EndSessionTest extends AcceptanceTest {

    @Test
    @DisplayName("SES-03 V7 시작 + 40분에 endedAt 없이 끝내면 → 200, done, endedReason user, endedAt 시작 + 40분, readSeconds 2400")
    void endWithoutEndedAt() {
        TestUser user = signUp();
        String sessionId = startAtClock(user);
        clock().advance(Duration.ofMinutes(40));

        JsonNode session = expectJson(SessionRequests.end(user, sessionId), 200);

        assertThat(session.get("id").asString()).isEqualTo(sessionId);
        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedReason").asString()).isEqualTo("user");
        assertThat(session.get("startedAt").asString()).isEqualTo("2026-11-02T00:00:00Z");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T00:40:00Z");
        assertThat(session.get("readSeconds").asLong()).isEqualTo(2400);
        assertThat(session.get("photoCount").asInt()).isZero();
        JsonNode fetched = expectJson(SessionRequests.get(user, sessionId), 200);
        assertThat(fetched.get("status").asString()).isEqualTo("done");
        assertThat(fetched.get("readSeconds").asLong()).isEqualTo(2400);
    }

    @Test
    @DisplayName("SES-03 V8 서버 시각은 시작 + 4시간, endedAt은 시작 + 1시간이면 → endedAt 시작 + 1시간, readSeconds 3600")
    void endedAtFromApp() {
        TestUser user = signUp();
        String sessionId = startAtClock(user);
        clock().advance(Duration.ofHours(4));
        user = refreshed(user);

        JsonNode session = expectJson(SessionRequests.endAt(user, sessionId, "2026-11-02T01:00:00Z"), 200);

        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedReason").asString()).isEqualTo("user");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T01:00:00Z");
        assertThat(session.get("readSeconds").asLong()).isEqualTo(3600);
    }

    @Test
    @DisplayName("SES-03 V9 endedAt이 시작보다 이전이면 → 200, endedAt 시작 시각, readSeconds 0")
    void endedAtBeforeStart() {
        TestUser user = signUp();
        String sessionId = startAtClock(user);
        clock().advance(Duration.ofMinutes(30));

        JsonNode session = expectJson(SessionRequests.endAt(user, sessionId, "2026-11-01T23:00:00Z"), 200);

        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T00:00:00Z");
        assertThat(session.get("readSeconds").asLong()).isZero();
    }

    @Test
    @DisplayName("SES-03 V9 endedAt이 서버 현재보다 미래면 → 200, endedAt 서버 현재(시작 + 30분), readSeconds 1800")
    void endedAtInFuture() {
        TestUser user = signUp();
        String sessionId = startAtClock(user);
        clock().advance(Duration.ofMinutes(30));

        JsonNode session = expectJson(SessionRequests.endAt(user, sessionId, "2026-11-02T02:00:00Z"), 200);

        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T00:30:00Z");
        assertThat(session.get("readSeconds").asLong()).isEqualTo(1800);
    }

    @Test
    @DisplayName("SES-03 V9 endedAt 형식이 틀리면 → 422 VALIDATION_FAILED, 세션은 open 그대로 / 맞는 형식으로 다시 끝내면 → 200")
    void endedAtMalformed() {
        TestUser user = signUp();
        String sessionId = startAtClock(user);
        clock().advance(Duration.ofMinutes(30));

        expectError(SessionRequests.endAt(user, sessionId, "어제 저녁"), 422, "VALIDATION_FAILED");
        expectError(SessionRequests.endAt(user, sessionId, "2026-11-02 00:20:00"), 422, "VALIDATION_FAILED");

        assertThat(expectJson(SessionRequests.get(user, sessionId), 200)
                        .get("status")
                        .asString())
                .isEqualTo("open");
        JsonNode session = expectJson(SessionRequests.endAt(user, sessionId, "2026-11-02T00:20:00Z"), 200);
        assertThat(session.get("readSeconds").asLong()).isEqualTo(1200);
    }

    @Test
    @DisplayName("SES-03 V10 끝난 세션에 다른 endedAt으로 다시 끝내면 → 200, endedAt·readSeconds 처음 값 그대로")
    void endIsIdempotent() {
        TestUser user = signUp();
        String sessionId = startAtClock(user);
        clock().advance(Duration.ofMinutes(40));
        JsonNode first = expectJson(SessionRequests.end(user, sessionId), 200);
        assertThat(first.get("readSeconds").asLong()).isEqualTo(2400);
        clock().advance(Duration.ofMinutes(20));
        user = refreshed(user);

        JsonNode again = expectJson(SessionRequests.endAt(user, sessionId, "2026-11-02T00:50:00Z"), 200);
        JsonNode withoutEndedAt = expectJson(SessionRequests.end(user, sessionId), 200);

        for (JsonNode session : new JsonNode[] {again, withoutEndedAt}) {
            assertThat(session.get("status").asString()).isEqualTo("done");
            assertThat(session.get("endedReason").asString()).isEqualTo("user");
            assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T00:40:00Z");
            assertThat(session.get("readSeconds").asLong()).isEqualTo(2400);
        }
    }

    @Test
    @DisplayName("SES-03 V22 남의 세션을 끝내면 → 404 NOT_FOUND, 그 세션은 주인에게 open 그대로 / 없는 세션 ID → 404 NOT_FOUND")
    void otherUsersSession() {
        TestUser owner = signUp();
        String sessionId = startAtClock(owner);
        TestUser stranger = signUp();
        clock().advance(Duration.ofMinutes(10));

        expectHiddenFromOtherUser(
                stranger,
                c -> c.post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange());

        JsonNode session = expectJson(SessionRequests.get(owner, sessionId), 200);
        assertThat(session.get("status").asString()).isEqualTo("open");
        assertThat(session.get("endedAt").isNull()).isTrue();
        expectError(SessionRequests.end(owner, "se_00000000000000000000"), 404, "NOT_FOUND");
        expectError(SessionRequests.end(owner, "not-a-session"), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("SES-03 V23 POST /sessions/{id}/end에 토큰이 없으면 → 401 UNAUTHORIZED, 세션은 open 그대로")
    void loginRequired() {
        TestUser owner = signUp();
        String sessionId = startAtClock(owner);

        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange());

        assertThat(expectJson(SessionRequests.get(owner, sessionId), 200)
                        .get("status")
                        .asString())
                .isEqualTo("open");
    }

    /** 새 책으로 지금 시각(테스트 처음이면 START)에 세션을 시작한다 */
    private static String startAtClock(TestUser user) {
        return SessionRequests.startId(user, BookRequests.addId(user, "끝낼 책"));
    }
}
