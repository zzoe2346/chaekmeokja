package com.chaekmeokja.acceptance.reminderdailyreview;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.tuple;

import com.chaekmeokja.acceptance.reminderdailyreview.ReminderRows.Row;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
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
 * RVW-04·P-RVW-03 사용자마다 날마다 오늘의 문장을 고른다.
 * 한 번도 뽑히지 않은 문장이 먼저이고 그중 먼저 남긴 것부터, 다음은 마지막으로 뽑힌 날이 가장 오래된 것. 오늘 남긴 문장은 다음 날부터,
 * 후보가 없으면 {@code highlight_id = null} 행. 알림을 껐어도 고른다.
 * <p>
 * 날짜는 모두 {@code Asia/Seoul} 현지 날짜다. 문장은 그날 12:00 KST에 남긴다. 예약 작업은 {@link ReminderTicks}로 직접 부른다.
 */
class Rvw04PickOrderTest extends AcceptanceTest {

    private static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    private ReminderRows rows;
    private WorkerResults worker;
    private ReminderTicks ticks;

    @BeforeEach
    void setUpRows() {
        rows = new ReminderRows(dataSource);
        worker = new WorkerResults(dataSource);
        ticks = new ReminderTicks(context);
    }

    @Test
    @DisplayName(
            "RVW-04 P-RVW-03 V1 문장 A(11/1)·B(11/2)·C(11/3)를 남김, 11/4 0시 넘어 tick → 오늘 행이 A / 11/5 → B / 11/6 → C / 11/7 → A(마지막 날짜가 가장 오래됨)")
    void picksNeverPickedFirstThenOldestPicked() {
        clock().set(kst("2026-11-01T12:00"));
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String bookId = ReminderSetup.addBook(user, "고르는 책");
        String a = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "문장 A는 11월 1일에 남겼다"), "문장 A는 11월 1일에 남겼다");
        clock().set(kst("2026-11-02T12:00"));
        user = refreshed(user);
        String b = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "문장 B는 11월 2일에 남겼다"), "문장 B는 11월 2일에 남겼다");
        clock().set(kst("2026-11-03T12:00"));
        user = refreshed(user);
        String c = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "문장 C는 11월 3일에 남겼다"), "문장 C는 11월 3일에 남겼다");

        clock().set(kst("2026-11-04T00:01"));
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a));

        clock().set(kst("2026-11-05T00:01"));
        ticks.tick();
        clock().set(kst("2026-11-06T00:01"));
        ticks.tick();
        clock().set(kst("2026-11-07T00:01"));
        ticks.tick();

        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(
                        tuple(LocalDate.parse("2026-11-04"), a),
                        tuple(LocalDate.parse("2026-11-05"), b),
                        tuple(LocalDate.parse("2026-11-06"), c),
                        tuple(LocalDate.parse("2026-11-07"), a));
    }

    @Test
    @DisplayName("RVW-04 P-RVW-03 V2 11/4 10:00 KST에 D를 남김, 11/4의 행이 이미 있음 → 11/4는 그대로 A / 11/5에 D가 한 번도 안 뽑혀 먼저 나옴")
    void sentenceLeftTodayWaitsUntilTomorrow() {
        // V2는 A와 D만 말한다. B·C까지 있으면 11/5에는 먼저 남긴 B가 나오므로 A 하나만 남긴다
        clock().set(kst("2026-11-01T12:00"));
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String bookId = ReminderSetup.addBook(user, "기다리는 책");
        String a = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "문장 A는 먼저 남겼다"), "문장 A는 먼저 남겼다");

        clock().set(kst("2026-11-04T00:01"));
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a));

        clock().set(kst("2026-11-04T10:00"));
        user = refreshed(user);
        String d = rows.confirmed(
                ReminderSetup.leave(user, worker, bookId, "문장 D는 11월 4일 아침에 남겼다"), "문장 D는 11월 4일 아침에 남겼다");
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a));

        clock().set(kst("2026-11-05T00:01"));
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a), tuple(LocalDate.parse("2026-11-05"), d));
    }

    @Test
    @DisplayName(
            "RVW-04 P-RVW-03 V3 문장 없는 사용자 tick → highlight_id = null 행 하나, todayReview: null, 그날 문장을 남기고 다시 tick → 행은 그대로 하나, 여전히 null")
    void noCandidateMakesNullRowForTheDay() {
        clock().set(kst("2026-11-04T10:00"));
        TestUser user = signUp();
        ReminderSetup.startSettings(user);

        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), null));
        assertThat(library(user).get("todayReview").isNull()).isTrue();

        String bookId = ReminderSetup.addBook(user, "오늘 남기는 책");
        ReminderSetup.leave(user, worker, bookId, "오늘 남긴 문장은 내일부터 후보다");
        ticks.tick();

        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), null));
        assertThat(library(user).get("todayReview").isNull()).isTrue();
    }

    @Test
    @DisplayName("RVW-04 P-RVW-03 V4 dismissed 문장과 지운 문장만 있음 → null 행 / 그 밖에 confirmed 하나 → 그 문장")
    void dismissedAndDeletedAreNotCandidates() {
        clock().set(kst("2026-11-02T12:00"));
        TestUser only = signUp();
        ReminderSetup.startSettings(only);
        TestUser withConfirmed = signUp();
        ReminderSetup.startSettings(withConfirmed);
        // 두 사람 모두 11/2에 confirmed 하나(곧 지움)와 dismissed 하나를 남긴다. 거르지 않으면 이것들이 먼저 남겨 먼저 뽑힌다
        for (TestUser user : List.of(only, withConfirmed)) {
            String bookId = ReminderSetup.addBook(user, "거르는 책");
            String session = ReminderSetup.leave(user, worker, bookId, List.of("지울 문장이다"), "표시만 하고 고르지 않았다");
            ReminderSetup.deleteHighlight(user, rows.confirmed(session, "지울 문장이다"));
        }
        clock().set(kst("2026-11-03T12:00"));
        TestUser control = refreshed(withConfirmed);
        String kept = rows.confirmed(
                ReminderSetup.leave(control, worker, ReminderSetup.addBook(control, "남기는 책"), "남겨 둔 confirmed 문장"),
                "남겨 둔 confirmed 문장");

        clock().set(kst("2026-11-04T00:01"));
        ticks.tick();

        assertThat(rows.rows(only.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), null));
        assertThat(rows.rows(control.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), kept));
    }

    @Test
    @DisplayName("RVW-04 P-RVW-03 V6 알림을 끈 사용자도 tick 뒤 오늘 행이 있고 날마다 다음 문장으로 넘어감")
    void picksEvenWhenNotificationsOff() {
        clock().set(kst("2026-11-01T12:00"));
        TestUser user = signUp();
        ReminderSetup.settings(user, Map.of("reviewEnabled", false));
        String bookId = ReminderSetup.addBook(user, "알림 끈 책");
        String a = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "알림을 꺼도 A는 뽑힌다"), "알림을 꺼도 A는 뽑힌다");
        clock().set(kst("2026-11-02T12:00"));
        user = refreshed(user);
        String b =
                rows.confirmed(ReminderSetup.leave(user, worker, bookId, "알림을 꺼도 B는 다음 날 뽑힌다"), "알림을 꺼도 B는 다음 날 뽑힌다");

        clock().set(kst("2026-11-04T00:01"));
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a));

        clock().set(kst("2026-11-05T00:01"));
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a), tuple(LocalDate.parse("2026-11-05"), b));
    }

    private static JsonNode library(TestUser user) {
        return expectJson(user.api().get().uri("/library").exchange(), 200);
    }

    private static Instant kst(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(SEOUL).toInstant();
    }
}
