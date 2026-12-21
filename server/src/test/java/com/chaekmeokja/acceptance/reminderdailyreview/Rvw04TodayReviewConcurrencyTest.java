package com.chaekmeokja.acceptance.reminderdailyreview;

import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.kst;
import static com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRequests.todayReview;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRows.Held;
import com.chaekmeokja.acceptance.reminderdailyreview.TodayReviewRows.Raw;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.LocalDate;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import tools.jackson.databind.JsonNode;

/**
 * RVW-04 같은 날 한 번(위험: 동시성, 만들기). 예약 작업과
 * {@code GET /library}가 겹쳐 모두 "그날 행이 없다"고 본 뒤 만들어도 행은 하나이고 모두 같은 행을 쓴다.
 * <p>
 * 겹침은 {@link TodayReviewRows#holdRowWhile}이 만든다: 그날 행을 커밋하지 않고 넣어 두고, 네 요청이 모두 그 행 뒤에서 기다리는 것을 본 뒤
 * 되돌린다. 작업은 DB의 모든 사용자를 도므로, 먼저 그날 작업을 한 번 돌려 다른 사용자의 그날 행을 만들어 둔다. 그래야 두 작업이 곧바로 이
 * 사용자에게 와서 기다린다.
 */
class Rvw04TodayReviewConcurrencyTest extends AcceptanceTest {

    private static final LocalDate DAY = LocalDate.parse("2026-11-20");
    private static final LocalDate NEXT_DAY = LocalDate.parse("2026-11-21");

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("RVW-04 V7 같은 사용자에게 tick 두 개와 GET /library 두 개를 동시에 → 그날 행 1개, 네 응답의 reviewId 같음 / 대조: 다음 날 → 새 행 1개")
    void tickAndLibraryTogetherMakeOneRow() {
        ReminderRows rows = new ReminderRows(dataSource);
        TodayReviewRows reviews = new TodayReviewRows(dataSource);
        WorkerResults worker = new WorkerResults(dataSource);
        ReminderTicks ticks = new ReminderTicks(context);

        // 다른 사용자들의 11/20 행을 먼저 만들어 둔다(이 사용자는 아직 없다)
        clock().set(kst("2026-11-20T09:00"));
        ticks.tick();

        clock().set(kst("2026-11-19T12:00"));
        TestUser signedUp = signUp();
        ReminderSetup.startSettings(signedUp);
        String a = rows.confirmed(
                ReminderSetup.leave(signedUp, worker, ReminderSetup.addBook(signedUp, "겹치는 책"), "겹쳐도 한 번 뽑히는 문장"),
                "겹쳐도 한 번 뽑히는 문장");

        clock().set(kst("2026-11-20T09:00"));
        TestUser user = refreshed(signedUp);
        assertThat(reviews.raw(user.id())).isEmpty();

        Held<List<String>> held = reviews.holdRowWhile(
                user.id(),
                DAY,
                4,
                () -> Concurrently.run(4, i -> {
                    if (i < 2) {
                        ticks.tick();
                        return null;
                    }
                    JsonNode today = todayReview(user);
                    return today.isObject() ? today.get("reviewId").asString() : null;
                }));

        assertThat(held.waited()).as("네 요청이 모두 그날 행 앞에서 기다렸다(겹침)").isEqualTo(4);
        List<Raw> dayRows = reviews.raw(user.id());
        assertThat(dayRows).extracting(Raw::reviewDate).containsExactly(DAY);
        String reviewId = dayRows.get(0).reviewId();
        assertThat(reviewId).startsWith("rv_").doesNotStartWith("rv_hold");
        assertThat(held.result().subList(2, 4)).containsExactly(reviewId, reviewId);
        assertThat(rows.rows(user.id()))
                .extracting(ReminderRows.Row::highlightId)
                .containsExactly(a);

        // 대조: 다음 날에는 새 행이 하나 생긴다
        clock().set(kst("2026-11-21T09:00"));
        TestUser nextDay = refreshed(user);
        JsonNode next = todayReview(nextDay);
        assertThat(reviews.raw(nextDay.id())).extracting(Raw::reviewDate).containsExactly(DAY, NEXT_DAY);
        String nextReviewId = reviews.reviewId(nextDay.id(), NEXT_DAY);
        assertThat(nextReviewId).isNotEqualTo(reviewId);
        assertThat(next.isObject()).isTrue();
        assertThat(next.get("reviewId").asString()).isEqualTo(nextReviewId);
    }
}
