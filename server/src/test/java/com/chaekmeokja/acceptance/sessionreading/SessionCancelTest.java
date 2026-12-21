package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 독서 세션 취소. {@code POST /sessions/{sessionId}/cancel}은 열린 세션을 기록 없이 지운다.
 * 모든 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)부터 시작한다. 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로
 * 그 뒤 요청은 {@code refreshed(user)}로 부른다.
 */
class SessionCancelTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "사진 0장인 열린 세션을 취소하면 → 204, GET /sessions/{id} 404 NOT_FOUND, GET /books/{bookId}의 sessions에 없고 sessionTotal은 끝낸 세션만 센 1, 서재 openSession null")
    void cancelEmptyOpenSession() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "취소할 책");
        // 대조: 같은 책의 끝낸 세션은 책 상세에 남는다
        String endedSession = SessionRequests.startId(user, bookId);
        clock().advance(Duration.ofMinutes(10));
        expectJson(SessionRequests.end(user, endedSession), 200);
        String sessionId = SessionRequests.startId(user, bookId);
        assertThat(expectJson(BookRequests.library(user), 200)
                        .get("openSession")
                        .isNull())
                .isFalse();

        CancelRequests.cancel(user, sessionId).expectStatus().isNoContent();

        expectError(SessionRequests.get(user, sessionId), 404, "NOT_FOUND");
        JsonNode book = expectJson(BookRequests.get(user, bookId), 200);
        List<String> ids = new ArrayList<>();
        book.get("sessions").forEach(s -> ids.add(s.get("id").asString()));
        assertThat(ids).containsExactly(endedSession);
        assertThat(ids).doesNotContain(sessionId);
        assertThat(book.get("sessionTotal").asInt()).isEqualTo(1);
        assertThat(expectJson(BookRequests.library(user), 200)
                        .get("openSession")
                        .isNull())
                .isTrue();
    }

    @Test
    @DisplayName("취소한 세션을 끝내거나 다시 취소하면 → 둘 다 404 NOT_FOUND, 책 상세 sessions에 생기지 않음")
    void canceledSessionIsGone() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "두 번 취소할 책");
        String sessionId = SessionRequests.startId(user, bookId);
        CancelRequests.cancel(user, sessionId).expectStatus().isNoContent();

        expectError(SessionRequests.end(user, sessionId), 404, "NOT_FOUND");
        expectError(CancelRequests.cancel(user, sessionId), 404, "NOT_FOUND");

        JsonNode book = expectJson(BookRequests.get(user, bookId), 200);
        assertThat(book.get("sessions")).isEmpty();
        assertThat(book.get("sessionTotal").asInt()).isZero();
    }

    @Test
    @DisplayName("남의 세션을 취소하면 → 404 NOT_FOUND, 그 세션은 주인에게 open 그대로 / 없는 세션 ID → 404 NOT_FOUND / 주인이 취소하면 → 204")
    void otherUsersOrMissingSession() {
        TestUser owner = signUp();
        String sessionId = SessionRequests.startId(owner, BookRequests.addId(owner, "주인의 책"));
        TestUser stranger = signUp();

        expectHiddenFromOtherUser(stranger, c -> CancelRequests.cancel(c, sessionId));

        JsonNode session = expectJson(SessionRequests.get(owner, sessionId), 200);
        assertThat(session.get("status").asString()).isEqualTo("open");
        assertThat(session.get("endedAt").isNull()).isTrue();
        expectError(CancelRequests.cancel(owner, "se_00000000000000000000"), 404, "NOT_FOUND");
        expectError(CancelRequests.cancel(owner, "not-a-session"), 404, "NOT_FOUND");
        assertThat(expectJson(SessionRequests.get(owner, sessionId), 200)
                        .get("status")
                        .asString())
                .isEqualTo("open");

        CancelRequests.cancel(owner, sessionId).expectStatus().isNoContent();
        expectError(SessionRequests.get(owner, sessionId), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("토큰 없이 취소하면 → 401 UNAUTHORIZED, 세션은 open 그대로")
    void loginRequired() {
        TestUser owner = signUp();
        String sessionId = SessionRequests.startId(owner, BookRequests.addId(owner, "로그인 없이 취소할 책"));

        expectLoginRequired(api(), c -> CancelRequests.cancel(c, sessionId));

        assertThat(expectJson(SessionRequests.get(owner, sessionId), 200)
                        .get("status")
                        .asString())
                .isEqualTo("open");
    }

    @Test
    @DisplayName(
            "사진 없이 끝낸 done 세션·사진 있게 끝낸 reviewing 세션을 취소하면 → 409 SESSION_CLOSED, 상태·endedAt·photoCount·사진 행 그대로 / 열린 세션 → 204")
    void endedSessionsAreClosed() {
        CancelRows rows = new CancelRows(dataSource);
        TestUser user = signUp();
        String doneSession = SessionRequests.startId(user, BookRequests.addId(user, "끝낸 책"));
        clock().advance(Duration.ofMinutes(10));
        JsonNode done = expectJson(SessionRequests.end(user, doneSession), 200);
        assertThat(done.get("status").asString()).isEqualTo("done");
        String reviewingSession = SessionRequests.startId(user, BookRequests.addId(user, "되짚어 볼 책"));
        String photoId = CancelRequests.registeredPhoto(user, reviewingSession, 1);
        clock().advance(Duration.ofMinutes(10));
        JsonNode reviewing = expectJson(SessionRequests.end(user, reviewingSession), 200);
        assertThat(reviewing.get("status").asString()).isEqualTo("reviewing");

        expectError(CancelRequests.cancel(user, doneSession), 409, "SESSION_CLOSED");
        expectError(CancelRequests.cancel(user, reviewingSession), 409, "SESSION_CLOSED");

        JsonNode doneAfter = expectJson(SessionRequests.get(user, doneSession), 200);
        assertThat(doneAfter.get("status").asString()).isEqualTo("done");
        assertThat(doneAfter.get("endedAt").asString()).isEqualTo("2026-11-02T00:10:00Z");
        assertThat(doneAfter.get("readSeconds").asLong()).isEqualTo(600);
        JsonNode reviewingAfter = expectJson(SessionRequests.get(user, reviewingSession), 200);
        assertThat(reviewingAfter.get("status").asString()).isEqualTo("reviewing");
        assertThat(reviewingAfter.get("endedAt").asString()).isEqualTo("2026-11-02T00:20:00Z");
        assertThat(reviewingAfter.get("photoCount").asInt()).isEqualTo(1);
        assertThat(rows.photoExists(photoId)).isTrue();
        assertThat(rows.deletionsOf("photos/" + photoId + ".jpg")).isZero();

        // 대조: 같은 사용자의 열린 세션은 취소된다
        String openSession = SessionRequests.startId(user, BookRequests.addId(user, "열린 책"));
        CancelRequests.cancel(user, openSession).expectStatus().isNoContent();
        expectError(SessionRequests.get(user, openSession), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName(
            "시작 + 6시간 1초에 열린 채 둔 세션을 취소하면 → 409 SESSION_CLOSED, GET하면 done, endedReason auto, readSeconds 21600 / 시작 + 5시간 59분에 취소 → 204")
    void autoEndedSessionIsClosed() {
        TestUser forgotten = signUp();
        String forgottenSession = SessionRequests.startId(forgotten, BookRequests.addId(forgotten, "잊은 책"));
        TestUser beforeLimit = signUp();
        String beforeLimitSession = SessionRequests.startId(beforeLimit, BookRequests.addId(beforeLimit, "곧 취소할 책"));

        clock().advance(Duration.ofHours(5).plusMinutes(59));
        beforeLimit = refreshed(beforeLimit);
        CancelRequests.cancel(beforeLimit, beforeLimitSession).expectStatus().isNoContent();
        expectError(SessionRequests.get(beforeLimit, beforeLimitSession), 404, "NOT_FOUND");

        clock().advance(Duration.ofMinutes(1).plusSeconds(1));
        forgotten = refreshed(forgotten);

        expectError(CancelRequests.cancel(forgotten, forgottenSession), 409, "SESSION_CLOSED");

        JsonNode session = expectJson(SessionRequests.get(forgotten, forgottenSession), 200);
        assertThat(session.get("status").asString()).isEqualTo("done");
        assertThat(session.get("endedReason").asString()).isEqualTo("auto");
        assertThat(session.get("endedAt").asString()).isEqualTo("2026-11-02T06:00:00Z");
        assertThat(session.get("readSeconds").asLong()).isEqualTo(21600);
    }

    @Test
    @DisplayName(
            "다 읽은 책으로 시작 + 2분에 시작한 세션을 10분 뒤 취소하면 → 책 status reading, lastReadAt 시작 + 2분 그대로 / 취소 전 새 세션 → 409 SESSION_ALREADY_OPEN, 취소 뒤 바로 새 세션 → 201")
    void bookKeepsStartChangesAndNewSessionStarts() {
        TestUser user = signUp();
        String bookId = BookRequests.addId(user, "다시 펼친 책");
        BookRequests.finish(user, bookId);
        String nextBook = BookRequests.addId(user, "다음 책");
        clock().advance(Duration.ofMinutes(2));
        String sessionId = SessionRequests.startId(user, bookId);
        JsonNode started = expectJson(BookRequests.get(user, bookId), 200);
        assertThat(started.get("status").asString()).isEqualTo("reading");
        assertThat(started.get("lastReadAt").asString()).isEqualTo("2026-11-02T00:02:00Z");
        clock().advance(Duration.ofMinutes(10));
        expectError(SessionRequests.start(user, nextBook), 409, "SESSION_ALREADY_OPEN");

        CancelRequests.cancel(user, sessionId).expectStatus().isNoContent();

        JsonNode book = expectJson(BookRequests.get(user, bookId), 200);
        assertThat(book.get("status").asString()).isEqualTo("reading");
        assertThat(book.get("lastReadAt").asString()).isEqualTo("2026-11-02T00:02:00Z");

        JsonNode next = expectJson(SessionRequests.start(user, nextBook), 201);
        assertThat(next.get("id").asString()).isNotEqualTo(sessionId);
        assertThat(next.get("bookId").asString()).isEqualTo(nextBook);
        assertThat(next.get("status").asString()).isEqualTo("open");
        assertThat(next.get("startedAt").asString()).isEqualTo("2026-11-02T00:12:00Z");
    }
}
