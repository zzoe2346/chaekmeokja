package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestClock;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * LIB-04 책 상세의 세션 보충: 상세를 읽을 때 만료 세션 닫기, PATCH 응답, 만료 세션 닫기와 책 잠금이 겹칠 때
 * (PATCH /books/{bookId} 응답도 GET과 같은 본문).
 * 모든 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)에 시작하므로 자동 종료 시각은 2026-11-02T06:00:00Z다.
 * 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로 그 뒤 요청은 {@code refreshed(user)}로 부른다.
 */
class Lib04BookSessionsMoreTest extends AcceptanceTest {

    private static final int ROUNDS = 10;

    @Test
    @DisplayName(
            "LIB-04 V16 6시간 지난 열린 세션이 있는 책의 상세 → 5시간 59분에는 sessions에 없고 sessionTotal 0 / 6시간 1초에는 그 세션이 readSeconds 21600으로 sessions에 있고 sessionTotal 1")
    void detailClosesExpiredSession() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "잊은 책");
        String sessionId = SessionRequests.startId(user, bookId);

        clock().advance(Duration.ofHours(5).plusMinutes(59));
        user = refreshed(user);
        JsonNode before = expectJson(BookRequests.get(user, bookId), 200);
        assertThat(before.get("sessions")).isEmpty();
        assertThat(before.get("sessionTotal").asInt()).isZero();

        clock().advance(Duration.ofMinutes(1).plusSeconds(1));

        // 그 세션을 GET /sessions/{id}로 보지 않는다. 상세가 스스로 닫아야 보인다
        JsonNode after = expectJson(BookRequests.get(user, bookId), 200);
        assertThat(after.get("sessionTotal").asInt()).isEqualTo(1);
        assertThat(after.get("sessions")).hasSize(1);
        JsonNode session = after.get("sessions").get(0);
        assertThat(session.get("id").asString()).isEqualTo(sessionId);
        assertThat(session.get("startedAt").asString()).isEqualTo("2026-11-02T00:00:00Z");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T06:00:00Z");
        assertThat(session.get("readSeconds").asLong()).isEqualTo(21600);
        assertThat(session.get("highlightCount").asInt()).isZero();
    }

    @Test
    @DisplayName("LIB-04 V16 끝난 세션이 있는 책을 PATCH하면 → 응답의 sessions·sessionTotal이 GET /books/{id}와 같다")
    void patchResponseHasSessions() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "고칠 책");
        for (int i = 0; i < 2; i++) {
            String sessionId = SessionRequests.startId(user, bookId);
            clock().advance(Duration.ofMinutes(10));
            expectJson(SessionRequests.end(user, sessionId), 200);
        }

        JsonNode patched = expectJson(patchTitle(user, bookId, "고친 제목"), 200);
        JsonNode got = expectJson(BookRequests.get(user, bookId), 200);

        assertThat(patched.get("title").asString()).isEqualTo("고친 제목");
        assertThat(patched.get("sessionTotal").asInt()).isEqualTo(2);
        assertThat(patched.get("sessions")).hasSize(2);
        assertThat(patched).isEqualTo(got);
    }

    @Test
    @DisplayName("LIB-04 V20 6시간 지난 열린 세션이 있을 때 다른 책 시작과 그 책 PATCH를 동시에 × 10회 → 시작 201, PATCH 200, 500 없음")
    void startOtherBookWhilePatchingExpiredBook() {
        for (int round = 0; round < ROUNDS; round++) {
            clock().set(TestClock.START);
            TestUser user = signUp();
            String bookA = BookRequests.addId(user, "잊은 책");
            String bookB = BookRequests.addId(user, "새 책");
            SessionRequests.startId(user, bookA);
            clock().advance(Duration.ofHours(6).plusSeconds(1));
            TestUser fresh = refreshed(user);
            String title = "고친 제목 " + round;

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(SessionRequests.start(fresh, bookB))
                            : ApiResponse.of(patchTitle(fresh, bookA, title)));

            assertThat(responses.get(0).status()).as("round %d 시작", round).isEqualTo(201);
            assertThat(responses.get(1).status()).as("round %d PATCH", round).isEqualTo(200);
            assertThat(responses.get(1).body().get("title").asString()).isEqualTo(title);
        }
    }

    @Test
    @DisplayName("LIB-05 V20 6시간 지난 열린 세션이 있을 때 다른 책 시작과 그 책 지우기를 동시에 × 10회 → 시작 201, 지우기 204, 500 없음")
    void startOtherBookWhileDeletingExpiredBook() {
        for (int round = 0; round < ROUNDS; round++) {
            clock().set(TestClock.START);
            TestUser user = signUp();
            String bookA = BookRequests.addId(user, "잊은 책");
            String bookB = BookRequests.addId(user, "새 책");
            SessionRequests.startId(user, bookA);
            clock().advance(Duration.ofHours(6).plusSeconds(1));
            TestUser fresh = refreshed(user);

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(SessionRequests.start(fresh, bookB))
                            : ApiResponse.of(delete(fresh, bookA)));

            assertThat(responses.get(0).status()).as("round %d 시작", round).isEqualTo(201);
            assertThat(responses.get(1).status()).as("round %d 지우기", round).isEqualTo(204);
            assertThat(BookRequests.get(fresh, bookA)
                            .returnResult(byte[].class)
                            .getStatus()
                            .value())
                    .isEqualTo(404);
        }
    }

    @Test
    @DisplayName("LIB-04 V20 6시간 지난 열린 세션이 있는 그 책으로 시작과 그 책 PATCH를 동시에 × 20회 → 시작 201, PATCH 200, 500 없음")
    void startSameBookWhilePatchingIt() {
        for (int round = 0; round < 20; round++) {
            clock().set(TestClock.START);
            TestUser user = signUp();
            String bookA = BookRequests.addId(user, "잊은 책");
            SessionRequests.startId(user, bookA);
            clock().advance(Duration.ofHours(6).plusSeconds(1));
            TestUser fresh = refreshed(user);
            String title = "고친 제목 " + round;

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(SessionRequests.start(fresh, bookA))
                            : ApiResponse.of(patchTitle(fresh, bookA, title)));

            assertThat(responses.get(0).status()).as("round %d 시작", round).isEqualTo(201);
            assertThat(responses.get(1).status()).as("round %d PATCH", round).isEqualTo(200);
        }
    }

    @Test
    @DisplayName("LIB-05 V20 6시간 지난 열린 세션이 있는 그 책으로 시작과 그 책 지우기를 동시에 × 20회 → 매번 (201, 409) 또는 (404, 204), 500 없음")
    void startSameBookWhileDeletingIt() {
        for (int round = 0; round < 20; round++) {
            clock().set(TestClock.START);
            TestUser user = signUp();
            String bookA = BookRequests.addId(user, "잊은 책");
            SessionRequests.startId(user, bookA);
            clock().advance(Duration.ofHours(6).plusSeconds(1));
            TestUser fresh = refreshed(user);

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(SessionRequests.start(fresh, bookA))
                            : ApiResponse.of(delete(fresh, bookA)));

            List<Integer> statuses =
                    List.of(responses.get(0).status(), responses.get(1).status());
            assertThat(statuses).as("round %d (시작, 지우기)", round).isIn(List.of(201, 409), List.of(404, 204));
        }
    }

    private static RestTestClient.ResponseSpec patchTitle(TestUser user, String bookId, String title) {
        return user.api()
                .patch()
                .uri("/books/{bookId}", bookId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("title", title))
                .exchange();
    }

    private static RestTestClient.ResponseSpec delete(TestUser user, String bookId) {
        return user.api().delete().uri("/books/{bookId}", bookId).exchange();
    }
}
