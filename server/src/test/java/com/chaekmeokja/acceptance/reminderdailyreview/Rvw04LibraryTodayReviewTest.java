package com.chaekmeokja.acceptance.reminderdailyreview;

import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.kst;
import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.library;
import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.todayReview;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.tuple;

import com.chaekmeokja.acceptance.reminderdailyreview.ReminderRows.Row;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import tools.jackson.databind.JsonNode;

/**
 * RVW-04 {@code GET /library}의 {@code todayReview}.
 * {@code { reviewId, highlight: { id, text, bookTitle, page, savedAt } }}이고 알림 설정과 상관없이 준다. 오늘 행이 없으면 그 자리에서 만든다.
 * 날짜는 {@code Asia/Seoul} 현지 날짜다. 문장은 {@link ReminderSetup}이 쪽수 132의 사진 한 장으로 남긴다.
 */
class Rvw04LibraryTodayReviewTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    private ReminderRows rows;
    private TodayReviewRows reviews;
    private WorkerResults worker;
    private ReminderTicks ticks;

    @BeforeEach
    void setUpRows() {
        rows = new ReminderRows(dataSource);
        reviews = new TodayReviewRows(dataSource);
        worker = new WorkerResults(dataSource);
        ticks = new ReminderTicks(context);
    }

    @Test
    @DisplayName(
            "RVW-04 V11 오늘 행이 A → todayReview의 reviewId(rv_), highlight.id·text(고친 글이면 고친 글)·bookTitle·page·savedAt")
    void todayReviewShowsTodaysSentence() {
        clock().set(Instant.parse("2026-11-01T03:00:00Z")); // 11/1 12:00 KST
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String bookId = ReminderSetup.addBook(user, "오늘의 복습 책");
        String a = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "원문 A는 이렇게 읽혔다"), "원문 A는 이렇게 읽혔다");
        TodayReviewRequests.editHighlight(user, a, "고친 A는 이렇게 읽힌다");

        clock().set(kst("2026-11-04T09:00"));
        user = refreshed(user);
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a));

        JsonNode today = todayReview(user);

        assertThat(today.isObject()).isTrue();
        assertThat(today.get("reviewId").asString())
                .startsWith("rv_")
                .isEqualTo(reviews.reviewId(user.id(), LocalDate.parse("2026-11-04")));
        JsonNode highlight = today.get("highlight");
        assertThat(highlight.get("id").asString()).isEqualTo(a);
        assertThat(highlight.get("text").asString()).isEqualTo("고친 A는 이렇게 읽힌다");
        assertThat(highlight.get("bookTitle").asString()).isEqualTo("오늘의 복습 책");
        assertThat(highlight.get("page").asInt()).isEqualTo(132);
        assertThat(highlight.get("savedAt").asString()).endsWith("Z");
        assertThat(Instant.parse(highlight.get("savedAt").asString())).isEqualTo(Instant.parse("2026-11-01T03:00:00Z"));
    }

    @Test
    @DisplayName("RVW-04 V12 알림 끈 사용자 → 같은 모양으로 나옴 / 켠 사용자와 같은 규칙")
    void notificationsOffStillGetsTodayReview() {
        clock().set(kst("2026-11-01T12:00"));
        TestUser off = signUp();
        ReminderSetup.settings(off, Map.of("reviewEnabled", false, "reviewTime", "21:00", "timeZone", "Asia/Seoul"));
        TestUser on = signUp();
        ReminderSetup.startSettings(on);
        String offBook = ReminderSetup.addBook(off, "알림 끈 사람의 책");
        String onBook = ReminderSetup.addBook(on, "알림 켠 사람의 책");
        String offA = rows.confirmed(ReminderSetup.leave(off, worker, offBook, "끈 사람의 A"), "끈 사람의 A");
        String onA = rows.confirmed(ReminderSetup.leave(on, worker, onBook, "켠 사람의 A"), "켠 사람의 A");
        clock().set(kst("2026-11-02T12:00"));
        off = refreshed(off);
        on = refreshed(on);
        String offB = rows.confirmed(ReminderSetup.leave(off, worker, offBook, "끈 사람의 B"), "끈 사람의 B");
        String onB = rows.confirmed(ReminderSetup.leave(on, worker, onBook, "켠 사람의 B"), "켠 사람의 B");

        clock().set(kst("2026-11-04T09:00"));
        off = refreshed(off);
        on = refreshed(on);
        JsonNode offToday = todayReview(off);
        JsonNode onToday = todayReview(on);

        assertThat(offToday.isObject()).isTrue();
        assertThat(fieldNames(offToday)).containsExactlyInAnyOrder("reviewId", "highlight");
        assertThat(fieldNames(offToday.get("highlight")))
                .containsExactlyInAnyOrder("id", "text", "bookTitle", "page", "savedAt");
        assertThat(fieldNames(offToday)).containsExactlyInAnyOrderElementsOf(fieldNames(onToday));
        assertThat(fieldNames(offToday.get("highlight")))
                .containsExactlyInAnyOrderElementsOf(fieldNames(onToday.get("highlight")));
        assertThat(offToday.get("highlight").get("id").asString()).isEqualTo(offA);
        assertThat(offToday.get("highlight").get("text").asString()).isEqualTo("끈 사람의 A");
        assertThat(offToday.get("highlight").get("bookTitle").asString()).isEqualTo("알림 끈 사람의 책");
        assertThat(onToday.get("highlight").get("id").asString()).isEqualTo(onA);

        clock().set(kst("2026-11-05T09:00"));
        off = refreshed(off);
        on = refreshed(on);
        assertThat(todayReview(off).get("highlight").get("id").asString()).isEqualTo(offB);
        assertThat(todayReview(on).get("highlight").get("id").asString()).isEqualTo(onB);
    }

    @Test
    @DisplayName("RVW-04 V13 tick 전에 GET /library → 그 자리에서 행을 만들고 todayReview가 있음, 뒤의 tick은 새 행을 만들지 않음")
    void libraryMakesTodayRowBeforeTick() {
        clock().set(kst("2026-11-01T12:00"));
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String a = rows.confirmed(
                ReminderSetup.leave(user, worker, ReminderSetup.addBook(user, "작업보다 먼저 연 책"), "작업보다 먼저 본 문장"),
                "작업보다 먼저 본 문장");

        clock().set(kst("2026-11-04T09:00"));
        user = refreshed(user);
        assertThat(rows.rows(user.id())).isEmpty();

        JsonNode today = todayReview(user);

        assertThat(today.isObject()).isTrue();
        assertThat(today.get("highlight").get("id").asString()).isEqualTo(a);
        String reviewId = reviews.reviewId(user.id(), LocalDate.parse("2026-11-04"));
        assertThat(today.get("reviewId").asString()).isEqualTo(reviewId);

        ticks.tick();

        assertThat(reviews.raw(user.id()))
                .extracting(TodayReviewRows.Raw::reviewDate, TodayReviewRows.Raw::reviewId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), reviewId));
        assertThat(todayReview(user).get("reviewId").asString()).isEqualTo(reviewId);
    }

    @Test
    @DisplayName("RVW-04 V16 A가 GET /library → A의 오늘 문장만, B의 reviewId·문장이 응답에 없음")
    void libraryShowsOnlyOwnTodayReview() {
        clock().set(kst("2026-11-01T12:00"));
        TestUser userA = signUp();
        ReminderSetup.startSettings(userA);
        TestUser userB = signUp();
        ReminderSetup.startSettings(userB);
        // B가 먼저 남긴다. 사용자를 거르지 않고 가장 먼저 남긴 문장을 고르면 A에게 B의 문장이 간다
        String bText = "B만의 문장이 여기 있다";
        String bHighlight =
                rows.confirmed(ReminderSetup.leave(userB, worker, ReminderSetup.addBook(userB, "B의 책"), bText), bText);
        clock().set(kst("2026-11-01T13:00"));
        userA = refreshed(userA);
        String aHighlight = rows.confirmed(
                ReminderSetup.leave(userA, worker, ReminderSetup.addBook(userA, "A의 책"), "A만의 문장이 여기 있다"),
                "A만의 문장이 여기 있다");

        clock().set(kst("2026-11-04T09:00"));
        userA = refreshed(userA);
        userB = refreshed(userB);
        ticks.tick();
        String bReviewId = reviews.reviewId(userB.id(), LocalDate.parse("2026-11-04"));
        JsonNode todayB = todayReview(userB);
        assertThat(todayB.isObject()).isTrue();
        assertThat(todayB.get("highlight").get("id").asString()).isEqualTo(bHighlight);

        JsonNode libraryA = library(userA);

        JsonNode today = libraryA.get("todayReview");
        assertThat(today.isObject()).isTrue();
        assertThat(today.get("reviewId").asString())
                .isEqualTo(reviews.reviewId(userA.id(), LocalDate.parse("2026-11-04")));
        assertThat(today.get("highlight").get("id").asString()).isEqualTo(aHighlight);
        String body = libraryA.toString();
        assertThat(body)
                .doesNotContain(bReviewId)
                .doesNotContain(bHighlight)
                .doesNotContain(bText)
                .doesNotContain("B의 책");
    }

    private static List<String> fieldNames(JsonNode node) {
        return node.properties().stream().map(Map.Entry::getKey).toList();
    }
}
