package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import java.time.Instant;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * {@code reviews} 표: 칸 목록과 사용자 행을 지울 때.
 */
class Rvw04ReviewTableTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("RVW-04 V37 reviews 표의 칸에 문장 글이 없음(칸 목록 확인)")
    void reviewsTableHasNoSentenceText() {
        ReminderRows rows = new ReminderRows(dataSource);

        assertThat(rows.reviewColumns())
                .containsExactlyInAnyOrder(
                        "id",
                        "public_id",
                        "user_id",
                        "highlight_id",
                        "review_date",
                        "push_status",
                        "push_attempts",
                        "push_claimed_at",
                        "push_sent_at",
                        "created_at",
                        "updated_at");
        assertThat(rows.reviewColumns()).doesNotContain("text", "edited_text", "body", "highlight_text");
    }

    @Test
    @DisplayName("RVW-04 P-DATA-01 V54 users 행을 DB에서 지움 → 그 사용자의 reviews 행이 없음(cascade) / 대조: 다른 사용자의 행은 남음")
    void deletingUserRowDeletesReviews() {
        ReminderRows rows = new ReminderRows(dataSource);
        ReminderTicks ticks = new ReminderTicks(context);
        String gone = rows.insertBareUser();
        String kept = rows.insertBareUser();
        long goneId = rows.userId(gone);
        long keptId = rows.userId(kept);
        clock().set(Instant.parse("2026-11-04T01:00:00Z")); // 11/4 10:00 KST

        ticks.tick();
        // 대조: 지우기 전에는 두 사람 모두 오늘 행이 있다
        assertThat(rows.reviewCount(goneId)).isEqualTo(1);
        assertThat(rows.reviewCount(keptId)).isEqualTo(1);

        rows.deleteUser(gone);

        assertThat(rows.reviewCount(goneId)).isZero();
        assertThat(rows.reviewCount(keptId)).isEqualTo(1);
    }
}
