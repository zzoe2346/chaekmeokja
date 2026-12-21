package com.chaekmeokja.acceptance.reminderdailyreview;

import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.todayReview;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.tuple;

import com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRows.Raw;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import tools.jackson.databind.JsonNode;

/**
 * RVW-04 시간대를 바꾼 사용자의 오늘(위험: 시간, 시간대를 바꾸는 경우).
 * 날짜가 앞으로 가면 그 날짜의 새 행, 뒤로 가면 이미 있는 그 날짜 행을 쓴다. 시각은 UTC로 적고 주석에 현지 시각을 단다.
 * 바꾸는 시각은 모두 UTC 11/5 03:00(서울 11/5 12:00, 뉴욕 11/4 22:00)이다.
 */
class Rvw04TodayReviewTimeZoneTest extends AcceptanceTest {

    private static final LocalDate NOV_4 = LocalDate.parse("2026-11-04");
    private static final LocalDate NOV_5 = LocalDate.parse("2026-11-05");
    private static final Instant SWITCH = Instant.parse("2026-11-05T03:00:00Z");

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
            "RVW-04 V10 11/4·11/5 행이 있는 서울 사용자가 시간대를 America/New_York(현지 11/4)으로 바꾸고 GET /library → reviewId가 11/4 행 것, 행 수 그대로 2")
    void movingBackUsesExistingRow() {
        clock().set(Instant.parse("2026-11-01T03:00:00Z")); // 11/1 12:00 KST
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String bookId = ReminderSetup.addBook(user, "뒤로 가는 책");
        String a = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "11/4에 뽑힐 A"), "11/4에 뽑힐 A");
        clock().set(Instant.parse("2026-11-02T03:00:00Z")); // 11/2 12:00 KST
        user = refreshed(user);
        String b = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "11/5에 뽑힐 B"), "11/5에 뽑힐 B");

        clock().set(Instant.parse("2026-11-04T03:00:00Z")); // 11/4 12:00 KST
        ticks.tick();
        clock().set(SWITCH); // 11/5 12:00 KST
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(ReminderRows.Row::reviewDate, ReminderRows.Row::highlightId)
                .containsExactly(tuple(NOV_4, a), tuple(NOV_5, b));
        String nov4 = reviews.reviewId(user.id(), NOV_4);
        String nov5 = reviews.reviewId(user.id(), NOV_5);

        user = refreshed(user);
        ReminderSetup.settings(user, Map.of("timeZone", "America/New_York")); // 현지 11/4 22:00
        JsonNode today = todayReview(user);

        assertThat(today.isObject()).isTrue();
        assertThat(today.get("reviewId").asString()).isEqualTo(nov4);
        assertThat(today.get("highlight").get("id").asString()).isEqualTo(a);
        assertThat(reviews.raw(user.id()))
                .extracting(Raw::reviewDate, Raw::reviewId)
                .containsExactly(tuple(NOV_4, nov4), tuple(NOV_5, nov5));
    }

    @Test
    @DisplayName(
            "RVW-04 V44 11/5 행만 있는 서울 사용자가 America/New_York(현지 11/4)으로 바꾸고 GET /library → 11/4 행이 새로 생기고 11/5 행도 그대로, 행 2")
    void movingBackToDateWithoutRowMakesIt() {
        clock().set(Instant.parse("2026-11-01T03:00:00Z")); // 11/1 12:00 KST
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String a = rows.confirmed(
                ReminderSetup.leave(user, worker, ReminderSetup.addBook(user, "뒤로 가며 새로 만드는 책"), "하나뿐인 문장 A"),
                "하나뿐인 문장 A");

        clock().set(SWITCH); // 11/5 12:00 KST
        user = refreshed(user);
        ticks.tick();
        String nov5 = reviews.reviewId(user.id(), NOV_5);
        assertThat(reviews.raw(user.id())).extracting(Raw::reviewDate).containsExactly(NOV_5);

        ReminderSetup.settings(user, Map.of("timeZone", "America/New_York")); // 현지 11/4 22:00
        JsonNode today = todayReview(user);

        assertThat(reviews.raw(user.id())).extracting(Raw::reviewDate).containsExactly(NOV_4, NOV_5);
        String nov4 = reviews.reviewId(user.id(), NOV_4);
        assertThat(reviews.reviewId(user.id(), NOV_5)).isEqualTo(nov5);
        assertThat(nov4).isNotEqualTo(nov5);
        assertThat(today.isObject()).isTrue();
        assertThat(today.get("reviewId").asString()).isEqualTo(nov4);
        assertThat(today.get("highlight").get("id").asString()).isEqualTo(a);
    }

    @Test
    @DisplayName(
            "RVW-04 V45 현지 11/4 행이 있는 뉴욕 사용자가 Asia/Seoul로 바꾸고 UTC 11/5 03:00에 GET /library → 11/5 행이 새로 생기고 reviewId가 11/4 행과 다름 / 대조: 같은 날 다시 부름 → 11/5 행 그대로, 같은 reviewId")
    void movingForwardMakesNewRow() {
        clock().set(Instant.parse("2026-11-01T03:00:00Z"));
        TestUser user = signUp();
        ReminderSetup.settings(
                user, Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "America/New_York"));
        ReminderSetup.leave(user, worker, ReminderSetup.addBook(user, "앞으로 가는 책"), "뉴욕에서 남긴 문장");

        clock().set(SWITCH); // 뉴욕 11/4 22:00
        user = refreshed(user);
        ticks.tick();
        assertThat(reviews.raw(user.id())).extracting(Raw::reviewDate).containsExactly(NOV_4);
        String nov4 = reviews.reviewId(user.id(), NOV_4);

        ReminderSetup.settings(user, Map.of("timeZone", "Asia/Seoul")); // 서울 11/5 12:00
        JsonNode today = todayReview(user);

        assertThat(reviews.raw(user.id())).extracting(Raw::reviewDate).containsExactly(NOV_4, NOV_5);
        String nov5 = reviews.reviewId(user.id(), NOV_5);
        assertThat(today.isObject()).isTrue();
        assertThat(today.get("reviewId").asString()).isEqualTo(nov5).isNotEqualTo(nov4);

        // 대조: 같은 날 다시 부르면 11/5 행 그대로
        clock().set(Instant.parse("2026-11-05T03:30:00Z")); // 서울 11/5 12:30
        JsonNode again = todayReview(user);
        assertThat(again.get("reviewId").asString()).isEqualTo(nov5);
        assertThat(reviews.raw(user.id()))
                .extracting(Raw::reviewDate, Raw::reviewId)
                .containsExactly(tuple(NOV_4, nov4), tuple(NOV_5, nov5));
    }
}
