package com.chaekmeokja.acceptance.reminderdailyreview;

import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.kst;
import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.todayReview;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.tuple;

import com.chaekmeokja.acceptance.reminderdailyreview.ReminderRows.Row;
import com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRows.Raw;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.LocalDate;
import javax.sql.DataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import tools.jackson.databind.JsonNode;

/**
 * RVW-04·P-RVW-03 오늘 문장을 지우면 그날은 복습이 없다. 다른 문장으로 바꾸지 않고, 행은 남아 그날 다시 고르지 않는다. 날짜는 {@code Asia/Seoul} 현지 날짜다.
 */
class Rvw04TodayReviewDeleteTest extends AcceptanceTest {

    private static final LocalDate NOV_4 = LocalDate.parse("2026-11-04");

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
            "RVW-04 P-RVW-03 V14 오늘 문장 A를 DELETE /highlights/{A} → todayReview: null, 행은 남고 다시 tick해도 다른 문장으로 바뀌지 않음 / 대조: 지우지 않은 문장 B를 지움 → todayReview는 A 그대로")
    void deletingTodaysSentenceLeavesNoReviewForTheDay() {
        clock().set(kst("2026-11-01T12:00"));
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String bookId = ReminderSetup.addBook(user, "지우는 책");
        String a = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "오늘 뽑힐 문장 A"), "오늘 뽑힐 문장 A");
        clock().set(kst("2026-11-02T12:00"));
        user = refreshed(user);
        String b = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "오늘이 아닌 문장 B"), "오늘이 아닌 문장 B");
        String c = rows.confirmed(ReminderSetup.leave(user, worker, bookId, "남아 있는 문장 C"), "남아 있는 문장 C");

        clock().set(kst("2026-11-04T09:00"));
        user = refreshed(user);
        ticks.tick();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(NOV_4, a));
        String reviewId = reviews.reviewId(user.id(), NOV_4);

        // 대조: 오늘 문장이 아닌 B를 지우면 오늘 문장은 A 그대로
        ReminderSetup.deleteHighlight(user, b);
        JsonNode afterB = todayReview(user);
        assertThat(afterB.isObject()).isTrue();
        assertThat(afterB.get("reviewId").asString()).isEqualTo(reviewId);
        assertThat(afterB.get("highlight").get("id").asString()).isEqualTo(a);

        ReminderSetup.deleteHighlight(user, a);
        assertThat(todayReview(user).isNull()).isTrue();
        assertThat(rows.rows(user.id()))
                .extracting(Row::reviewDate, Row::highlightId)
                .containsExactly(tuple(NOV_4, a));

        clock().set(kst("2026-11-04T10:00"));
        user = refreshed(user);
        ticks.tick();
        assertThat(reviews.raw(user.id()))
                .extracting(Raw::reviewDate, Raw::reviewId)
                .containsExactly(tuple(NOV_4, reviewId));
        assertThat(rows.rows(user.id()))
                .extracting(Row::highlightId)
                .containsExactly(a)
                .doesNotContain(c);
        assertThat(todayReview(user).isNull()).isTrue();
    }

    @Test
    @DisplayName(
            "RVW-04 P-RVW-03 V15 오늘 문장의 책을 DELETE /books/{id} → 행의 highlight_id null, todayReview: null, 다시 tick해도 행 하나")
    void deletingTodaysBookLeavesNoReviewForTheDay() {
        clock().set(kst("2026-11-01T12:00"));
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String deletedBook = ReminderSetup.addBook(user, "지울 책");
        String a = rows.confirmed(ReminderSetup.leave(user, worker, deletedBook, "지울 책의 문장 A"), "지울 책의 문장 A");
        clock().set(kst("2026-11-02T12:00"));
        user = refreshed(user);
        // 남는 책의 문장. 지운 뒤 다시 고르면 이것이 뽑힌다
        ReminderSetup.leave(user, worker, ReminderSetup.addBook(user, "남는 책"), "남는 책의 문장 B");

        clock().set(kst("2026-11-04T09:00"));
        user = refreshed(user);
        ticks.tick();
        JsonNode before = todayReview(user);
        assertThat(before.isObject()).isTrue();
        assertThat(before.get("highlight").get("id").asString()).isEqualTo(a);
        String reviewId = reviews.reviewId(user.id(), NOV_4);

        TodayReviewRequests.deleteBook(user, deletedBook);

        assertThat(reviews.raw(user.id())).containsExactly(new Raw(NOV_4, reviewId, null));
        assertThat(todayReview(user).isNull()).isTrue();

        clock().set(kst("2026-11-04T10:00"));
        user = refreshed(user);
        ticks.tick();
        assertThat(reviews.raw(user.id())).containsExactly(new Raw(NOV_4, reviewId, null));
        assertThat(todayReview(user).isNull()).isTrue();
    }
}
