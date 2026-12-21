package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestClock;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * SES-04 끝내기를 잊은 세션은 저절로 끝난다(P-SES-02, 시작 후 6시간).
 * 모든 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)에 시작하므로 자동 종료 시각은 2026-11-02T06:00:00Z다.
 * 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로 그 뒤 요청은 {@code refreshed(user)}로 부른다.
 */
class Ses04AutoEndTest extends AcceptanceTest {

    private static final String STARTED_AT = "2026-11-02T00:00:00Z";

    private static final String AUTO_ENDED_AT = "2026-11-02T06:00:00Z";

    private static final long SIX_HOURS_SECONDS = 21600;

    @Test
    @DisplayName(
            "SES-04 V11 시작 + 6시간 1초에 GET /sessions/{id} → done, endedReason auto, endedAt 시작 + 6시간, readSeconds 21600 / 시작 + 5시간 59분 → open")
    void autoEndedAfterSixHours() {
        TestUser early = signUp();
        String earlySession = startAtClock(early);
        TestUser late = signUp();
        String lateSession = startAtClock(late);

        clock().advance(Duration.ofHours(5).plusMinutes(59));
        early = refreshed(early);
        late = refreshed(late);
        JsonNode before = expectJson(SessionRequests.get(early, earlySession), 200);
        assertThat(before.get("status").asString()).isEqualTo("open");
        assertThat(before.get("endedAt").isNull()).isTrue();
        assertThat(before.get("endedReason").isNull()).isTrue();
        assertThat(before.get("readSeconds").isNull()).isTrue();

        clock().advance(Duration.ofMinutes(1).plusSeconds(1));

        // 5시간 59분에 한 번 본 세션도, 처음 보는 세션도 같은 결과다
        for (JsonNode session : new JsonNode[] {
            expectJson(SessionRequests.get(early, earlySession), 200),
            expectJson(SessionRequests.get(late, lateSession), 200)
        }) {
            expectAutoEnded(session);
        }
    }

    @Test
    @DisplayName(
            "SES-04 V12 6시간 지난 열린 세션이 있을 때 새로 시작 → 201, 옛 세션은 GET하면 done, endedReason auto, readSeconds 21600 / 6시간 전에는 → 409 SESSION_ALREADY_OPEN")
    void startClosesExpiredSessionFirst() {
        TestUser user = signUp();
        String oldBook = BookRequests.addId(user, "잊은 책");
        String newBook = BookRequests.addId(user, "새 책");
        String oldSession = SessionRequests.startId(user, oldBook);

        clock().advance(Duration.ofHours(5).plusMinutes(59));
        user = refreshed(user);
        expectError(SessionRequests.start(user, newBook), 409, "SESSION_ALREADY_OPEN");

        clock().advance(Duration.ofMinutes(1).plusSeconds(1));

        JsonNode started = expectJson(SessionRequests.start(user, newBook), 201);
        assertThat(started.get("id").asString()).isNotEqualTo(oldSession);
        assertThat(started.get("bookId").asString()).isEqualTo(newBook);
        assertThat(started.get("status").asString()).isEqualTo("open");
        assertThat(started.get("startedAt").asString()).isEqualTo("2026-11-02T06:00:01Z");

        JsonNode old = expectJson(SessionRequests.get(user, oldSession), 200);
        assertThat(old.get("bookId").asString()).isEqualTo(oldBook);
        expectAutoEnded(old);
    }

    @Test
    @DisplayName(
            "SES-04 V13 6시간 지난 세션에 끝(endedAt 없이·있이) → 200, endedReason auto, endedAt 시작 + 6시간, readSeconds 21600 / 5시간 59분에 끝 → endedReason user, readSeconds 21540")
    void endAfterSixHoursKeepsAuto() {
        TestUser withoutEndedAt = signUp();
        String sessionWithout = startAtClock(withoutEndedAt);
        TestUser withEndedAt = signUp();
        String sessionWith = startAtClock(withEndedAt);
        TestUser beforeLimit = signUp();
        String sessionBefore = startAtClock(beforeLimit);

        clock().advance(Duration.ofHours(5).plusMinutes(59));
        beforeLimit = refreshed(beforeLimit);
        JsonNode userEnded = expectJson(SessionRequests.end(beforeLimit, sessionBefore), 200);
        assertThat(userEnded.get("status").asString()).isEqualTo("done");
        assertThat(userEnded.get("endedReason").asString()).isEqualTo("user");
        assertThat(userEnded.get("endedAt").asString()).isEqualTo("2026-11-02T05:59:00Z");
        assertThat(userEnded.get("readSeconds").asLong()).isEqualTo(21540);

        clock().advance(Duration.ofMinutes(1).plusSeconds(1));
        withoutEndedAt = refreshed(withoutEndedAt);
        withEndedAt = refreshed(withEndedAt);

        expectAutoEnded(expectJson(SessionRequests.end(withoutEndedAt, sessionWithout), 200));
        // 앱이 6시간 안쪽 시각을 보내도 이미 자동으로 끝난 세션이라 사용자가 끝낸 것으로 바뀌지 않는다
        expectAutoEnded(expectJson(SessionRequests.endAt(withEndedAt, sessionWith, "2026-11-02T03:00:00Z"), 200));

        expectAutoEnded(expectJson(SessionRequests.get(withoutEndedAt, sessionWithout), 200));
        expectAutoEnded(expectJson(SessionRequests.get(withEndedAt, sessionWith), 200));
    }

    @Test
    @DisplayName(
            "SES-04 V14 6시간 지난 세션에 GET /sessions/{id} 다섯 개와 끝 하나를 동시에 × 5회 → 모두 200, 같은 endedAt 시작 + 6시간, endedReason auto")
    void concurrentReadsAndEndAgreeOnAutoEnd() {
        for (int round = 0; round < 5; round++) {
            clock().set(TestClock.START);
            TestUser signedUp = signUp();
            String sessionId = startAtClock(signedUp);
            clock().advance(Duration.ofHours(6).plusSeconds(1));
            TestUser user = refreshed(signedUp);

            List<ApiResponse> responses = Concurrently.run(
                    6,
                    i -> i < 5
                            ? ApiResponse.of(SessionRequests.get(user, sessionId))
                            : ApiResponse.of(SessionRequests.end(user, sessionId)));

            for (ApiResponse response : responses) {
                assertThat(response.status()).as("round %d", round).isEqualTo(200);
                assertThat(response.body().get("id").asString()).isEqualTo(sessionId);
                expectAutoEnded(response.body());
            }
            expectAutoEnded(expectJson(SessionRequests.get(user, sessionId), 200));
        }
    }

    /** 시작(START) + 6시간에 자동으로 끝난 세션 */
    private static void expectAutoEnded(JsonNode session) {
        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedReason").asString()).isEqualTo("auto");
        assertThat(session.get("startedAt").asString()).isEqualTo(STARTED_AT);
        assertThat(session.get("endedAt").asString()).isEqualTo(AUTO_ENDED_AT);
        assertThat(session.get("readSeconds").asLong()).isEqualTo(SIX_HOURS_SECONDS);
    }

    /** 새 책으로 지금 시각(테스트 처음이면 START)에 세션을 시작한다 */
    private static String startAtClock(TestUser user) {
        return SessionRequests.startId(user, BookRequests.addId(user, "잊을 책"));
    }
}
