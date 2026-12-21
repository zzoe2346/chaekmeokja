package com.chaekmeokja.acceptance.reminderdailyreview;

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
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * RVW-04 오늘의 문장은 그 사용자의 문장에서만 고른다(위험: 권한, 후보).
 */
class Rvw04PickOwnerTest extends AcceptanceTest {

    private static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("RVW-04 V5 A 사용자의 문장 2개, B 사용자의 문장 1개 → B의 오늘 행은 B의 문장, A의 문장은 B의 후보에 없음")
    void candidatesAreOnlyTheUsersOwn() {
        ReminderRows rows = new ReminderRows(dataSource);
        WorkerResults worker = new WorkerResults(dataSource);
        ReminderTicks ticks = new ReminderTicks(context);

        // A의 문장을 B의 것보다 먼저 남긴다. A의 문장이 B의 후보에 섞이면 한 번도 안 뽑혔고 먼저 남긴 A의 문장이 먼저 나온다
        clock().set(kst("2026-11-01T12:00"));
        TestUser userA = signUp();
        ReminderSetup.startSettings(userA);
        TestUser userB = signUp();
        ReminderSetup.startSettings(userB);
        String bookA = ReminderSetup.addBook(userA, "A의 책");
        String a1 = rows.confirmed(ReminderSetup.leave(userA, worker, bookA, "A가 처음 남긴 문장"), "A가 처음 남긴 문장");
        clock().set(kst("2026-11-02T12:00"));
        userA = refreshed(userA);
        String a2 = rows.confirmed(ReminderSetup.leave(userA, worker, bookA, "A가 다음에 남긴 문장"), "A가 다음에 남긴 문장");
        clock().set(kst("2026-11-03T12:00"));
        userB = refreshed(userB);
        String b1 = rows.confirmed(
                ReminderSetup.leave(userB, worker, ReminderSetup.addBook(userB, "B의 책"), "B가 남긴 하나뿐인 문장"),
                "B가 남긴 하나뿐인 문장");

        clock().set(kst("2026-11-04T00:01"));
        ticks.tick();
        // 이튿날에도 B의 후보는 b1 하나다. A의 a2는 한 번도 안 뽑혔지만 B의 것이 아니다
        clock().set(kst("2026-11-05T00:01"));
        ticks.tick();

        assertThat(rows.rows(userB.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), b1), tuple(LocalDate.parse("2026-11-05"), b1));
        assertThat(rows.rows(userB.id())).extracting(Row::highlightId).doesNotContain(a1, a2);
        // 대조: A는 자기 문장을 차례로 받는다
        assertThat(rows.rows(userA.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(LocalDate.parse("2026-11-04"), a1), tuple(LocalDate.parse("2026-11-05"), a2));
    }

    private static Instant kst(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(SEOUL).toInstant();
    }
}
