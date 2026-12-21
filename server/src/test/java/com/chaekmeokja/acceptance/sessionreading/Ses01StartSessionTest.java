package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * SES-01 사용자는 책을 골라 독서를 시작한다, P-SES-01. {@code POST /sessions}.
 */
class Ses01StartSessionTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "SES-01 V1 읽는 책으로 시작하면 → 201, 세션 한 개 모양, status open, photoCount 0, readSeconds null, 책의 lastReadAt이 시작 시각이고 서재 맨 위로 온다")
    void startReadingBook() {
        TestUser user = signUp();
        String older = BookRequests.addId(user, "먼저 넣은 책");
        clock().advance(Duration.ofMinutes(1));
        String newer = BookRequests.addId(user, "나중 넣은 책");
        clock().advance(Duration.ofMinutes(1));
        assertThat(ids(expectJson(BookRequests.list(user), 200).get("items"))).containsExactly(newer, older);

        JsonNode session = expectJson(SessionRequests.start(user, older), 201);

        assertThat(session.properties().stream().map(e -> e.getKey()).toList())
                .containsExactlyInAnyOrder(
                        "id",
                        "bookId",
                        "status",
                        "startedAt",
                        "endedAt",
                        "endedReason",
                        "photoCount",
                        "readSeconds",
                        "scan");
        assertThat(session.get("id").asString()).startsWith("se_");
        assertThat(session.get("bookId").asString()).isEqualTo(older);
        assertThat(session.get("status").asString()).isEqualTo("open");
        assertThat(session.get("startedAt").asString()).isEqualTo("2026-11-02T00:02:00Z");
        assertThat(session.get("endedAt").isNull()).isTrue();
        assertThat(session.get("endedReason").isNull()).isTrue();
        assertThat(session.get("photoCount").asInt()).isZero();
        assertThat(session.get("readSeconds").isNull()).isTrue();

        JsonNode book = expectJson(BookRequests.get(user, older), 200);
        assertThat(book.get("lastReadAt").asString()).isEqualTo("2026-11-02T00:02:00Z");
        assertThat(book.get("status").asString()).isEqualTo("reading");
        assertThat(ids(expectJson(BookRequests.list(user), 200).get("items"))).containsExactly(older, newer);
        assertThat(ids(expectJson(BookRequests.library(user), 200).get("readingBooks")))
                .containsExactly(older, newer);
    }

    @Test
    @DisplayName("SES-01 V2 다 읽은 책으로 시작하면 → 201, 책이 reading / 읽는 책으로 시작하면 → 상태 reading 그대로")
    void startFinishedBookTurnsReading() {
        TestUser user = signUp();
        String finished = BookRequests.addId(user, "다 읽은 책");
        BookRequests.finish(user, finished);
        String reading = BookRequests.addId(user, "읽는 책");
        assertThat(expectJson(BookRequests.get(user, finished), 200)
                        .get("status")
                        .asString())
                .isEqualTo("finished");

        String first =
                expectJson(SessionRequests.start(user, finished), 201).get("id").asString();

        assertThat(expectJson(BookRequests.get(user, finished), 200)
                        .get("status")
                        .asString())
                .isEqualTo("reading");

        expectJson(SessionRequests.end(user, first), 200);
        expectJson(SessionRequests.start(user, reading), 201);

        assertThat(expectJson(BookRequests.get(user, reading), 200)
                        .get("status")
                        .asString())
                .isEqualTo("reading");
    }

    @Test
    @DisplayName(
            "SES-01 V3 열린 세션이 있는데 다른 책으로 시작하면 → 409 SESSION_ALREADY_OPEN, details는 열린 세션의 sessionId·bookId, 새 책의 상태·lastReadAt 그대로 / 열린 세션을 끝낸 뒤 시작하면 → 201")
    void alreadyOpen() {
        TestUser user = signUp();
        String openBook = BookRequests.addId(user, "읽고 있는 책");
        String otherBook = BookRequests.addId(user, "다른 책");
        BookRequests.finish(user, otherBook);
        String sessionId = SessionRequests.startId(user, openBook);
        clock().advance(Duration.ofMinutes(10));

        JsonNode error = expectError(SessionRequests.start(user, otherBook), 409, "SESSION_ALREADY_OPEN");

        assertThat(error.get("details").get("sessionId").asString()).isEqualTo(sessionId);
        assertThat(error.get("details").get("bookId").asString()).isEqualTo(openBook);
        JsonNode untouched = expectJson(BookRequests.get(user, otherBook), 200);
        assertThat(untouched.get("status").asString()).isEqualTo("finished");
        assertThat(untouched.get("lastReadAt").isNull()).isTrue();

        expectJson(SessionRequests.end(user, sessionId), 200);
        JsonNode started = expectJson(SessionRequests.start(user, otherBook), 201);

        assertThat(started.get("bookId").asString()).isEqualTo(otherBook);
        assertThat(started.get("id").asString()).isNotEqualTo(sessionId);
    }

    @Test
    @DisplayName(
            "SES-01 V4 같은 사용자가 다섯 책으로 동시에 시작 × 10회 → 매번 201 한 번·나머지 409 SESSION_ALREADY_OPEN, 열린 세션 1개 / 다른 두 사용자가 동시에 시작 → 둘 다 201")
    void concurrentStarts() {
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            List<String> bookIds = new ArrayList<>();
            for (int i = 0; i < 5; i++) {
                bookIds.add(BookRequests.addId(user, "동시 " + round + "-" + i));
            }

            List<ApiResponse> responses =
                    Concurrently.run(5, i -> ApiResponse.of(SessionRequests.start(user, bookIds.get(i))));

            List<ApiResponse> created =
                    responses.stream().filter(r -> r.status() == 201).toList();
            assertThat(created).as("round %d 201 수", round).hasSize(1);
            String sessionId = created.get(0).body().get("id").asString();
            String winnerBook = created.get(0).body().get("bookId").asString();
            for (ApiResponse response : responses) {
                if (response.status() == 201) {
                    continue;
                }
                assertThat(response.status()).as("round %d", round).isEqualTo(409);
                assertThat(response.body().get("code").asString()).isEqualTo("SESSION_ALREADY_OPEN");
                assertThat(response.body().get("details").get("sessionId").asString())
                        .isEqualTo(sessionId);
                assertThat(response.body().get("details").get("bookId").asString())
                        .isEqualTo(winnerBook);
            }
            assertThat(expectJson(SessionRequests.get(user, sessionId), 200)
                            .get("status")
                            .asString())
                    .isEqualTo("open");
            for (String bookId : bookIds) {
                if (!bookId.equals(winnerBook)) {
                    assertThat(expectJson(BookRequests.get(user, bookId), 200)
                                    .get("lastReadAt")
                                    .isNull())
                            .isTrue();
                }
            }

            TestUser first = signUp();
            TestUser second = signUp();
            String firstBook = BookRequests.addId(first, "두 사용자 " + round);
            String secondBook = BookRequests.addId(second, "두 사용자 " + round);

            List<ApiResponse> pair = Concurrently.run(
                    2,
                    i -> ApiResponse.of(
                            i == 0
                                    ? SessionRequests.start(first, firstBook)
                                    : SessionRequests.start(second, secondBook)));

            assertThat(pair)
                    .extracting(ApiResponse::status)
                    .as("round %d 두 사용자", round)
                    .containsExactly(201, 201);
        }
    }

    @Test
    @DisplayName(
            "SES-01 V5 bookId 빈 값 → 422 VALIDATION_FAILED, 없는 책 → 404 NOT_FOUND / 그 뒤 내 책으로 시작하면 → 201 (bookId 없음은 서랍 세션, DrawerStartSessionTest)")
    void invalidBookId() {
        TestUser user = signUp();

        expectError(SessionRequests.start(user, ""), 422, "VALIDATION_FAILED");
        expectError(SessionRequests.start(user, "bk_00000000000000000000"), 404, "NOT_FOUND");

        String bookId = BookRequests.addId(user, "제대로 시작할 책");
        expectJson(SessionRequests.start(user, bookId), 201);
    }

    @Test
    @DisplayName("SES-01 V21 남의 책으로 시작하면 → 404 NOT_FOUND, 그 책의 상태·lastReadAt 그대로 / 내 책으로 시작하면 → 201")
    void otherUsersBook() {
        TestUser owner = signUp();
        String ownersBook = BookRequests.addId(owner, "남의 책");
        BookRequests.finish(owner, ownersBook);
        TestUser stranger = signUp();
        String strangersBook = BookRequests.addId(stranger, "내 책");
        clock().advance(Duration.ofMinutes(5));

        expectHiddenFromOtherUser(
                stranger,
                c -> c.post()
                        .uri("/sessions")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("bookId", ownersBook))
                        .exchange());

        JsonNode untouched = expectJson(BookRequests.get(owner, ownersBook), 200);
        assertThat(untouched.get("status").asString()).isEqualTo("finished");
        assertThat(untouched.get("lastReadAt").isNull()).isTrue();
        JsonNode started = expectJson(SessionRequests.start(stranger, strangersBook), 201);
        assertThat(started.get("bookId").asString()).isEqualTo(strangersBook);
    }

    @Test
    @DisplayName("SES-01 V23 POST /sessions에 토큰이 없으면 → 401 UNAUTHORIZED")
    void loginRequired() {
        String bookId = BookRequests.addId(signUp(), "로그인 확인");

        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/sessions")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("bookId", bookId))
                        .exchange());
    }

    private static List<String> ids(JsonNode items) {
        List<String> ids = new ArrayList<>();
        items.forEach(item -> ids.add(item.get("id").asString()));
        return ids;
    }
}
