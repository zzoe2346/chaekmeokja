package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 기록 탭의 달별 기록({@code GET /stats/monthly?month=}). 날짜와 때는 사용자 시간대(처음 값 Asia/Seoul)로 나눈다.
 */
class StatsMonthlyTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "STATS 11월에 2·3·5일 읽고 3일에 문장 2개(하나는 울림 5) → 읽은 날 3, 가장 긴 연속 2, 읽은 시간·때·날·울림·책별이 맞음. 대조군: 다른 사용자는 0, 10월은 비고 다음 달이 11월")
    void countsOneMonth() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookA = MySentenceSetup.addBook(user, "읽기만 한 책");
        String bookB = MySentenceSetup.addBook(user, "문장을 남긴 책");

        // 11월 2일 09:00 KST(아침) 30분. 시계를 1시간 넘게 옮기면 토큰이 끝나 read가 갱신한 사용자를 이어 쓴다
        user = read(user, bookA, Instant.parse("2026-11-02T00:00:00Z"), Duration.ofMinutes(30));
        // 11월 3일 21:00 KST(저녁) 60분
        user = read(user, bookA, Instant.parse("2026-11-03T12:00:00Z"), Duration.ofMinutes(60));
        // 11월 3일 22:30 KST(밤) 문장 2개, 읽은 시간 0초
        clock().set(Instant.parse("2026-11-03T13:30:00Z"));
        user = refreshed(user);
        Completed done = MySentenceSetup.complete(user, worker, bookB, Page.of("첫 문장", "둘째 문장"));
        String first = rows.confirmed(done.sessionId(), "첫 문장");
        expectJson(FeelRequests.save(user, first, 5, List.of(), ""), 200);
        // 11월 5일 13:00 KST(낮) 10분
        user = read(user, bookA, Instant.parse("2026-11-05T04:00:00Z"), Duration.ofMinutes(10));
        clock().set(Instant.parse("2026-11-20T00:00:00Z"));
        user = refreshed(user);

        JsonNode stats = monthly(user, "2026-11");

        assertThat(stats.get("month").asString()).isEqualTo("2026-11");
        assertThat(stats.get("timeZone").asString()).isEqualTo("Asia/Seoul");
        assertThat(stats.get("daysInMonth").asInt()).isEqualTo(30);
        assertThat(stats.get("readDays").asInt()).isEqualTo(3);
        assertThat(stats.get("longestStreak").asInt()).isEqualTo(2);
        assertThat(stats.get("sessionCount").asInt()).isEqualTo(4);
        assertThat(stats.get("readSeconds").asLong()).isEqualTo(6000);
        assertThat(stats.get("sentenceCount").asInt()).isEqualTo(2);
        assertThat(stats.get("bookCount").asInt()).isEqualTo(2);
        JsonNode time = stats.get("timeOfDay");
        assertThat(List.of(
                        time.get("morning").asLong(),
                        time.get("afternoon").asLong(),
                        time.get("evening").asLong(),
                        time.get("night").asLong()))
                .containsExactly(1800L, 600L, 3600L, 0L);
        JsonNode days = stats.get("days");
        assertThat(days.size()).isEqualTo(30);
        assertThat(days.get(1).get("day").asInt()).isEqualTo(2);
        assertThat(days.get(1).get("readSeconds").asLong()).isEqualTo(1800);
        assertThat(days.get(2).get("readSeconds").asLong()).isEqualTo(3600);
        assertThat(days.get(2).get("sentences").asInt()).isEqualTo(2);
        assertThat(days.get(3).get("readSeconds").asLong()).isZero();
        assertThat(ints(stats.get("feelings"))).containsExactly(0, 0, 0, 0, 1);
        JsonNode books = stats.get("books");
        assertThat(books.size()).isEqualTo(1);
        assertThat(books.get(0).get("id").asString()).isEqualTo(bookB);
        assertThat(books.get(0).get("title").asString()).isEqualTo("문장을 남긴 책");
        assertThat(books.get(0).get("sentences").asInt()).isEqualTo(2);
        assertThat(stats.get("previousMonth").isNull()).isTrue();
        assertThat(stats.get("nextMonth").isNull()).isTrue();

        JsonNode other = monthly(signUp(), "2026-11");
        assertThat(other.get("readDays").asInt()).isZero();
        assertThat(other.get("sentenceCount").asInt()).isZero();
        assertThat(other.get("books").size()).isZero();

        JsonNode october = monthly(user, "2026-10");
        assertThat(october.get("readDays").asInt()).isZero();
        assertThat(october.get("daysInMonth").asInt()).isEqualTo(31);
        assertThat(october.get("previousMonth").isNull()).isTrue();
        assertThat(october.get("nextMonth").asString()).isEqualTo("2026-11");
    }

    @Test
    @DisplayName(
            "STATS 11월 30일 23:30 KST와 12월 1일 00:30 KST에 시작한 독서 → 앞은 11월 30일, 뒤는 12월 1일에 셈. 12월의 지난달은 11월, month 없으면 이번 달")
    void splitsDaysInUserZone() {
        TestUser user = signUp();
        String book = MySentenceSetup.addBook(user, "자정 근처 책");
        user = read(user, book, Instant.parse("2026-11-30T14:30:00Z"), Duration.ofMinutes(20));
        user = read(user, book, Instant.parse("2026-11-30T15:30:00Z"), Duration.ofMinutes(15));
        clock().set(Instant.parse("2026-12-10T00:00:00Z"));
        user = refreshed(user);

        JsonNode november = monthly(user, "2026-11");
        assertThat(november.get("readDays").asInt()).isEqualTo(1);
        assertThat(november.get("days").get(29).get("readSeconds").asLong()).isEqualTo(1200);
        assertThat(november.get("nextMonth").asString()).isEqualTo("2026-12");

        JsonNode december = expectJson(user.api().get().uri("/stats/monthly").exchange(), 200);
        assertThat(december.get("month").asString()).isEqualTo("2026-12");
        assertThat(december.get("readDays").asInt()).isEqualTo(1);
        assertThat(december.get("days").get(0).get("readSeconds").asLong()).isEqualTo(900);
        assertThat(december.get("previousMonth").asString()).isEqualTo("2026-11");
        assertThat(december.get("nextMonth").isNull()).isTrue();
    }

    @ParameterizedTest
    @ValueSource(strings = {"2026-13", "2026-1", "abc", "2026-12"})
    @DisplayName("STATS 모양이 틀리거나 이번 달(11월)보다 뒤인 month → 422 VALIDATION_FAILED. 대조군: 2026-11은 200")
    void rejectsBadMonth(String month) {
        TestUser user = signUp();
        expectError(user.api().get().uri("/stats/monthly?month=" + month).exchange(), 422, "VALIDATION_FAILED");
        expectJson(user.api().get().uri("/stats/monthly?month=2026-11").exchange(), 200);
    }

    @Test
    @DisplayName("STATS 토큰 없이 → 401")
    void loginRequired() {
        expectLoginRequired(api(), c -> c.get().uri("/stats/monthly").exchange());
    }

    /** 그 시각에 독서를 시작해 그만큼 읽고 끝낸다. 시계를 옮겨 토큰을 갱신한 사용자를 돌려준다 */
    private TestUser read(TestUser before, String bookId, Instant startAt, Duration length) {
        clock().set(startAt);
        TestUser opener = refreshed(before);
        String sessionId = expectJson(
                        opener.api()
                                .post()
                                .uri("/sessions")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("bookId", bookId))
                                .exchange(),
                        201)
                .get("id")
                .asString();
        clock().advance(length);
        TestUser user = refreshed(opener);
        expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange(),
                200);
        return user;
    }

    private JsonNode monthly(TestUser user, String month) {
        return expectJson(user.api().get().uri("/stats/monthly?month=" + month).exchange(), 200);
    }

    private static List<Integer> ints(JsonNode array) {
        List<Integer> out = new ArrayList<>();
        array.forEach(n -> out.add(n.asInt()));
        return out;
    }
}
