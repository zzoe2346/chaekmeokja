package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * P-DATA-01 열린 세션이 있는 채로 지운 계정도 지운다. 책 삭제 경로는 안 끝난 세션이 있으면 409로 멈추지만, 1일 뒤에는 세션이 자동 종료된 때다.
 */
class PData01PurgeOpenSessionTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("P-DATA-01 V4 열린 세션(사진 1장)이 있는 채로 계정을 지우고 시계를 1일 움직여 purge() → 그 계정의 행이 모두 없음")
    void openSessionDoesNotBlockPurge() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser user = signUp();
        PurgeSetup.openAccount(user, "읽는 중에 지운 계정의 책");
        long userId = rows.internalId(user.id());
        assertThat(rows.openSessions(userId)).as("준비: 열린 세션").isEqualTo(1);
        assertThat(rows.count(userId, "page_images")).as("준비: 사진 1장").isEqualTo(1);
        PurgeSetup.deleteAccount(user);

        clock().advance(Duration.ofDays(1));
        purges.purge();

        assertThat(rows.counts(userId))
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
    }
}
