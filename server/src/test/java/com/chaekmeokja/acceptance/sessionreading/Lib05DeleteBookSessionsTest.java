package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.fail;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * LIB-05 읽는 중인 책은 지워지지 않고, 지운 책의 세션은 사라진다.
 * 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로 그 뒤 요청은 {@code refreshed(user)}로 부른다.
 */
class Lib05DeleteBookSessionsTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "LIB-05 V18 열린 세션이 있는 책 삭제 → 409 BOOK_HAS_OPEN_SESSION, 책과 세션이 남음 / 끝난 세션만 있는 책 삭제 → 204, 그 세션들이 GET /sessions/{id}에서 404")
    void openSessionBlocksDeleteEndedSessionsAreDeleted() {
        TestUser user = signUp();
        String readingBook = BookRequests.addId(user, "읽는 중인 책");
        String endedBook = BookRequests.addId(user, "끝난 세션만 있는 책");

        String firstEnded = SessionRequests.startId(user, endedBook);
        expectJson(SessionRequests.end(user, firstEnded), 200);
        String secondEnded = SessionRequests.startId(user, endedBook);
        expectJson(SessionRequests.end(user, secondEnded), 200);
        String openSession = SessionRequests.startId(user, readingBook);

        expectError(delete(user, readingBook), 409, "BOOK_HAS_OPEN_SESSION");

        expectJson(BookRequests.get(user, readingBook), 200);
        JsonNode stillOpen = expectJson(SessionRequests.get(user, openSession), 200);
        assertThat(stillOpen.get("status").asString()).isEqualTo("open");
        assertThat(stillOpen.get("bookId").asString()).isEqualTo(readingBook);

        delete(user, endedBook).expectStatus().isNoContent();

        expectError(BookRequests.get(user, endedBook), 404, "NOT_FOUND");
        expectError(SessionRequests.get(user, firstEnded), 404, "NOT_FOUND");
        expectError(SessionRequests.get(user, secondEnded), 404, "NOT_FOUND");
        // 다른 책의 열린 세션은 건드리지 않는다
        assertThat(expectJson(SessionRequests.get(user, openSession), 200)
                        .get("status")
                        .asString())
                .isEqualTo("open");
    }

    @Test
    @DisplayName("LIB-05 V19 6시간 지난 열린 세션의 책 삭제 → 204(먼저 닫힘), 그 세션 404 / 시작 + 5시간 59분에는 → 409 BOOK_HAS_OPEN_SESSION")
    void expiredOpenSessionIsClosedBeforeDelete() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "잊고 둔 책");
        String sessionId = SessionRequests.startId(user, bookId);

        clock().advance(Duration.ofHours(5).plusMinutes(59));
        user = refreshed(user);
        expectError(delete(user, bookId), 409, "BOOK_HAS_OPEN_SESSION");
        expectJson(BookRequests.get(user, bookId), 200);

        clock().advance(Duration.ofMinutes(1).plusSeconds(1));

        delete(user, bookId).expectStatus().isNoContent();

        expectError(BookRequests.get(user, bookId), 404, "NOT_FOUND");
        expectError(SessionRequests.get(user, sessionId), 404, "NOT_FOUND");
        assertThat(expectJson(BookRequests.library(user), 200)
                        .get("openSession")
                        .isNull())
                .isTrue();
    }

    @Test
    @DisplayName("LIB-05 V20 같은 책에 시작과 삭제를 동시에 × 10회 → 매번 (시작 201, 삭제 409) 또는 (시작 404, 삭제 204), 세션이 지운 책을 가리키는 일 없음")
    void concurrentStartAndDelete() {
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            String bookId = BookRequests.addId(user, "동시 시작·삭제 " + round);
            String otherBook = BookRequests.addId(user, "다른 책 " + round);

            List<ApiResponse> responses = Concurrently.run(
                    2, i -> ApiResponse.of(i == 0 ? SessionRequests.start(user, bookId) : delete(user, bookId)));
            ApiResponse start = responses.get(0);
            ApiResponse delete = responses.get(1);

            if (start.status() == 201 && delete.status() == 409) {
                assertThat(delete.body().get("code").asString())
                        .as("round %d", round)
                        .isEqualTo("BOOK_HAS_OPEN_SESSION");
                String sessionId = start.body().get("id").asString();
                expectJson(BookRequests.get(user, bookId), 200);
                JsonNode session = expectJson(SessionRequests.get(user, sessionId), 200);
                assertThat(session.get("status").asString())
                        .as("round %d", round)
                        .isEqualTo("open");
                assertThat(session.get("bookId").asString())
                        .as("round %d", round)
                        .isEqualTo(bookId);
            } else if (start.status() == 404 && delete.status() == 204) {
                assertThat(start.body().get("code").asString())
                        .as("round %d", round)
                        .isEqualTo("NOT_FOUND");
                expectError(BookRequests.get(user, bookId), 404, "NOT_FOUND");
                assertThat(expectJson(BookRequests.library(user), 200)
                                .get("openSession")
                                .isNull())
                        .as("round %d", round)
                        .isTrue();
                JsonNode started = expectJson(SessionRequests.start(user, otherBook), 201);
                assertThat(started.get("bookId").asString())
                        .as("round %d", round)
                        .isEqualTo(otherBook);
            } else {
                fail("round %d: (시작 %d, 삭제 %d)는 (201, 409)도 (404, 204)도 아니다", round, start.status(), delete.status());
            }
        }
    }

    /** {@code DELETE /books/{bookId}}. sessionreading의 BookRequests에는 삭제가 없어 여기 둔다 */
    private static RestTestClient.ResponseSpec delete(TestUser user, String bookId) {
        return user.api().delete().uri("/books/{bookId}", bookId).exchange();
    }
}
