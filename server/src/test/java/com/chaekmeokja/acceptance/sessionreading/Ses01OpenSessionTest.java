package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * SES-01 앱은 열 때 열린 세션으로 바로 간다. {@code GET /library}의 {@code openSession}.
 * 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)에 시작한다.
 * 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로 그 뒤 요청은 {@code refreshed(user)}로 부른다.
 */
class Ses01OpenSessionTest extends AcceptanceTest {

    private static final String STARTED_AT = "2026-11-02T00:00:00Z";

    @Test
    @DisplayName(
            "SES-01 V15 열린 세션이 있으면 → openSession이 키 { id, bookId, startedAt, photoCount }만 있고 그 세션의 id·bookId, startedAt 시작 시각, photoCount 0")
    void openSessionShown() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "읽는 책");
        String sessionId = SessionRequests.startId(user, bookId);
        clock().advance(Duration.ofMinutes(30));

        JsonNode openSession = library(user).get("openSession");

        assertThat(openSession.isObject()).isTrue();
        assertThat(openSession.properties().stream().map(e -> e.getKey()).toList())
                .containsExactlyInAnyOrder("id", "bookId", "startedAt", "photoCount");
        assertThat(openSession.get("id").asString()).isEqualTo(sessionId);
        assertThat(openSession.get("bookId").asString()).isEqualTo(bookId);
        assertThat(openSession.get("startedAt").asString()).isEqualTo(STARTED_AT);
        assertThat(openSession.get("photoCount").isNumber()).isTrue();
        assertThat(openSession.get("photoCount").asInt()).isZero();
    }

    @Test
    @DisplayName("SES-01 V15 열린 세션이 없으면(세션 없음·남의 세션만 열림·끝낸 뒤) → openSession null")
    void noOpenSessionIsNull() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "아직 안 읽은 책");
        TestUser stranger = signUp();
        SessionRequests.startId(stranger, BookRequests.addId(stranger, "남의 읽는 책"));

        JsonNode before = library(user);
        assertThat(before.has("openSession")).isTrue();
        assertThat(before.get("openSession").isNull()).isTrue();

        String sessionId = SessionRequests.startId(user, bookId);
        assertThat(library(user).get("openSession").get("id").asString()).isEqualTo(sessionId);
        expectJson(SessionRequests.end(user, sessionId), 200);

        JsonNode after = library(user);
        assertThat(after.has("openSession")).isTrue();
        assertThat(after.get("openSession").isNull()).isTrue();
    }

    @Test
    @DisplayName(
            "SES-01 V15 시작 후 6시간 1초가 지나면 → openSession null, 그 세션은 done·endedReason auto / 5시간 59분에는 → openSession이 그 세션")
    void expiredSessionIsNull() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startId(user, BookRequests.addId(user, "잊은 책"));

        clock().advance(Duration.ofHours(5).plusMinutes(59));
        user = refreshed(user);
        JsonNode beforeLimit = library(user).get("openSession");
        assertThat(beforeLimit.get("id").asString()).isEqualTo(sessionId);
        assertThat(beforeLimit.get("startedAt").asString()).isEqualTo(STARTED_AT);

        clock().advance(Duration.ofMinutes(1).plusSeconds(1));

        JsonNode library = library(user);
        assertThat(library.has("openSession")).isTrue();
        assertThat(library.get("openSession").isNull()).isTrue();

        JsonNode session = expectJson(SessionRequests.get(user, sessionId), 200);
        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedReason").asString()).isEqualTo("auto");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T06:00:00Z");
    }

    private static JsonNode library(TestUser user) {
        return expectJson(BookRequests.library(user), 200);
    }
}
