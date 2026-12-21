package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reminderdailyreview.ReminderRows.Row;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * RVW-04 오늘 = 그 사용자의 {@code users.time_zone}으로 본 지금의 날짜(위험: 시간). {@code review_date}는 행을 만들 때의 이 날짜다. 시각은 UTC로 적고 주석에 현지 시각을 단다.
 */
class Rvw04ReviewDateTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "RVW-04 V8 11/4 23:59 KST tick → 행 review_date 11/4 / 11/5 00:00 KST(UTC 11/4 15:00) tick → 11/5 행. UTC로는 같은 11/4 안에서 행 둘")
    void localMidnightStartsNewDay() {
        ReminderRows rows = new ReminderRows(dataSource);
        WorkerResults worker = new WorkerResults(dataSource);
        ReminderTicks ticks = new ReminderTicks(context);
        clock().set(Instant.parse("2026-11-01T03:00:00Z")); // 11/1 12:00 KST
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        ReminderSetup.leave(user, worker, ReminderSetup.addBook(user, "자정의 책"), "자정을 넘기는 문장");

        clock().set(Instant.parse("2026-11-04T14:59:00Z")); // 11/4 23:59 KST
        ticks.tick();
        assertThat(rows.rows(user.id())).extracting(Row::reviewDate).containsExactly(LocalDate.parse("2026-11-04"));

        clock().set(Instant.parse("2026-11-04T15:00:00Z")); // 11/5 00:00 KST
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate)
                .containsExactly(LocalDate.parse("2026-11-04"), LocalDate.parse("2026-11-05"));
        assertThat(rows.rows(user.id()))
                .extracting(Row::createdAt)
                .allSatisfy(createdAt -> assertThat(createdAt)
                        .isBetween(Instant.parse("2026-11-04T00:00:00Z"), Instant.parse("2026-11-04T23:59:59Z")));
    }

    @Test
    @DisplayName(
            "RVW-04 V9 America/New_York 사용자, UTC 11/5 03:00(현지 11/4 22:00) → review_date 11/4 / 대조: 같은 시각 Asia/Seoul 사용자 → 11/5")
    void reviewDateFollowsUserTimeZone() {
        ReminderRows rows = new ReminderRows(dataSource);
        ReminderTicks ticks = new ReminderTicks(context);
        clock().set(Instant.parse("2026-11-05T03:00:00Z"));
        TestUser newYork = signUp();
        ReminderSetup.startSettings(newYork);
        ReminderSetup.settings(newYork, Map.of("timeZone", "America/New_York"));
        TestUser seoul = signUp();
        ReminderSetup.startSettings(seoul);

        ticks.tick();

        assertThat(rows.rows(newYork.id())).extracting(Row::reviewDate).containsExactly(LocalDate.parse("2026-11-04"));
        assertThat(rows.rows(seoul.id())).extracting(Row::reviewDate).containsExactly(LocalDate.parse("2026-11-05"));
    }
}
