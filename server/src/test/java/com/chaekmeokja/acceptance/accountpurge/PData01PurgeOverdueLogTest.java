package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.LogCapture;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * P-DATA-01 {@code account-purge-within}(7일)을 넘겨 남은 계정이 있으면 서버 로그가 알린다. 남게 하는 것은 V5와 같은 트리거다.
 */
class PData01PurgeOverdueLogTest extends AcceptanceTest {

    private static final String OVERDUE = "account purge overdue";

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "P-DATA-01 V7 지우기가 실패해 남은 계정이 7일 안이면 → account purge overdue 로그 없음 / 시계를 8일 움직여 purge() → ERROR 로그 account purge overdue count=1")
    void overdueAccountIsLogged() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        PurgeSetup.endedAccount(a, "기한을 넘길 계정의 책");
        long aId = rows.internalId(a.id());
        PurgeSetup.deleteAccount(a);

        try (PurgeRows.Blocker blocker = rows.blockSessionDelete(aId)) {
            clock().advance(Duration.ofDays(1));
            try (LogCapture logs = LogCapture.start()) {
                logs.mark("7일 안 purge 시작");
                purges.purge();

                assertThat(logs.text()).contains("7일 안 purge 시작").doesNotContain(OVERDUE);
            }
            assertThat(rows.count(aId, "users")).as("준비: 실패해 남음").isEqualTo(1);

            clock().advance(Duration.ofDays(7));
            try (LogCapture logs = LogCapture.start()) {
                logs.mark("8일 뒤 purge 시작");
                purges.purge();

                assertThat(logs.text()).contains("8일 뒤 purge 시작");
                assertThat(logs.atLeast("ERROR"))
                        .anySatisfy(line -> assertThat(line).contains(OVERDUE + " count=1"));
            }
        }
    }
}
