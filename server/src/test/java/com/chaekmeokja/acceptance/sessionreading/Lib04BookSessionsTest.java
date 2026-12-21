package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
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
 * LIB-04 사용자는 책 상세에서 그 책의 세션들을 본다. {@code GET /books/{bookId}}의 {@code sessions}·{@code sessionTotal}.
 * 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로 시계를 움직일 때마다 {@code refreshed(user)}로 갈아 끼운다.
 */
class Lib04BookSessionsTest extends AcceptanceTest {

    /** 세션 하나를 읽는 시간. 끝낼 때 endedAt을 보내지 않으므로 서버 현재 시각이 endedAt이 된다 */
    private static final Duration READ = Duration.ofMinutes(10);

    /** 세션을 끝내고 다음 세션을 시작하기까지 */
    private static final Duration GAP = Duration.ofMinutes(1);

    @Test
    @DisplayName(
            "LIB-04 V16 끝난 세션 21개 + 열린 세션 1개인 책 → sessions 20개(started_at 최근 순, 열린 세션 없음), sessionTotal 21, 한 줄은 { id, startedAt, endedAt, readSeconds 600, highlightCount 0 }")
    void recentEndedSessions() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "세션 많은 책");

        // 세션 i(1부터)는 2026-11-02T00:00:00Z + (i-1)×11분에 시작해 10분 뒤 끝난다. 21번째는 03:40에 시작, 03:50에 끝
        List<String> ended = new ArrayList<>();
        for (int i = 0; i < 21; i++) {
            String sessionId = SessionRequests.startId(user, bookId);
            clock().advance(READ);
            user = refreshed(user);
            expectJson(SessionRequests.end(user, sessionId), 200);
            ended.add(sessionId);
            clock().advance(GAP);
            user = refreshed(user);
        }
        // 03:51에 시작. 가장 최근이라 들어 있으면 맨 앞에 온다. 6시간 전이라 자동 종료되지 않는다
        String openSession = SessionRequests.startId(user, bookId);

        JsonNode book = expectJson(BookRequests.get(user, bookId), 200);

        assertThat(book.get("sessionTotal").asInt()).isEqualTo(21);
        JsonNode sessions = book.get("sessions");
        assertThat(sessions.isArray()).isTrue();
        assertThat(sessions).hasSize(20);

        List<String> ids = new ArrayList<>();
        sessions.forEach(s -> ids.add(s.get("id").asString()));
        assertThat(ids).doesNotContain(openSession);
        // 최근 순: 21번째부터 2번째까지. 가장 오래된 1번째는 빠진다
        assertThat(ids).containsExactlyElementsOf(ended.subList(1, 21).reversed());

        JsonNode newest = sessions.get(0);
        assertThat(newest.propertyNames())
                .containsExactlyInAnyOrder("id", "startedAt", "endedAt", "readSeconds", "highlightCount");
        assertThat(newest.get("startedAt").asString()).isEqualTo("2026-11-02T03:40:00Z");
        assertThat(newest.get("endedAt").asString()).isEqualTo("2026-11-02T03:50:00Z");
        JsonNode oldest = sessions.get(19);
        assertThat(oldest.get("startedAt").asString()).isEqualTo("2026-11-02T00:11:00Z");
        assertThat(oldest.get("endedAt").asString()).isEqualTo("2026-11-02T00:21:00Z");

        for (JsonNode session : sessions) {
            assertThat(session.propertyNames())
                    .containsExactlyInAnyOrder("id", "startedAt", "endedAt", "readSeconds", "highlightCount");
            assertThat(session.get("readSeconds").asLong()).isEqualTo(600);
            assertThat(session.get("highlightCount").asInt()).isZero();
        }
    }

    @Test
    @DisplayName(
            "LIB-04 V17 세션 없는 책 → sessions [], sessionTotal 0, 나머지 칸(id, title, author, status, highlightCount, lastReadAt, createdAt)은 기존과 같다")
    void bookWithoutSessions() {
        TestUser user = signUp();
        String bookId = addWithAuthor(user, "세션 없는 책", "저자");
        // 대조: 같은 사용자의 다른 책에는 끝난 세션이 있다. 그 세션은 이 책 상세에 섞이지 않는다
        String otherBook = BookRequests.addId(user, "세션 있는 책");
        String otherSession = SessionRequests.startId(user, otherBook);
        expectJson(SessionRequests.end(user, otherSession), 200);
        assertThat(expectJson(BookRequests.get(user, otherBook), 200)
                        .get("sessionTotal")
                        .asInt())
                .isEqualTo(1);

        JsonNode book = expectJson(BookRequests.get(user, bookId), 200);

        assertThat(book.propertyNames())
                .containsExactlyInAnyOrder(
                        "id",
                        "title",
                        "author",
                        "status",
                        "highlightCount",
                        "actionCount",
                        "lastReadAt",
                        "createdAt",
                        "sessions",
                        "sessionTotal");
        assertThat(book.get("sessions").isArray()).isTrue();
        assertThat(book.get("sessions")).isEmpty();
        assertThat(book.get("sessionTotal").asInt()).isZero();

        assertThat(book.get("id").asString()).isEqualTo(bookId);
        assertThat(book.get("title").asString()).isEqualTo("세션 없는 책");
        assertThat(book.get("author").asString()).isEqualTo("저자");
        assertThat(book.get("status").asString()).isEqualTo("reading");
        assertThat(book.get("highlightCount").asInt()).isZero();
        assertThat(book.get("lastReadAt").isNull()).isTrue();
        assertThat(book.get("createdAt").asString()).isEqualTo("2026-11-02T00:00:00Z");
    }

    /** {@code POST /books}로 저자가 있는 책을 추가한다. sessionreading의 BookRequests는 제목만 받는다 */
    private static String addWithAuthor(TestUser user, String title, String author) {
        return expectJson(
                        user.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("title", title, "author", author))
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }
}
