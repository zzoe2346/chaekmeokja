package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reminderdailyreview.ReminderRows.Row;
import com.chaekmeokja.acceptance.support.ReminderSmallBatchTest;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * RVW-04 예약 작업은 살아 있는 사용자를 {@code batch-size}명씩 끝까지 돈다. 묶음 크기는 {@link ReminderSmallBatchTest}가 2로 둔다.
 * <p>
 * DB는 다른 테스트와 같이 쓰므로 작업이 훑는 사용자는 다섯보다 많다. 이 테스트가 만든 다섯 명만 확인한다.
 */
class Rvw04BatchTest extends ReminderSmallBatchTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("RVW-04 V42 batch-size 2, 사용자 5명 → tick 한 번에 다섯 모두 행")
    void oneTickCoversAllBatches() {
        ReminderRows rows = new ReminderRows(dataSource);
        ReminderTicks ticks = new ReminderTicks(context);
        clock().set(Instant.parse("2026-11-04T01:00:00Z")); // 11/4 10:00 KST
        List<TestUser> users = new ArrayList<>();
        for (int i = 0; i < 5; i++) {
            TestUser user = signUp();
            ReminderSetup.startSettings(user);
            users.add(user);
        }

        ticks.tick();

        for (TestUser user : users) {
            assertThat(rows.rows(user.id()))
                    .as(user.id())
                    .extracting(Row::reviewDate)
                    .containsExactly(LocalDate.parse("2026-11-04"));
        }
    }
}
