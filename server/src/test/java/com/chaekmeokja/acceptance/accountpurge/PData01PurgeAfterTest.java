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
 * P-DATA-01 지운 뒤 {@code account-purge-after}(1d)를 기다렸다 지운다.
 */
class PData01PurgeAfterTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "P-DATA-01 V3 A는 1d - 1s 전에, C는 1d 전에 지운 상태로 purge() → C의 행이 모두 없음 / A와 지우지 않은 B의 users 행과 책이 남음. 1초 더 움직여 purge() → A도 없음, B는 그대로")
    void purgeWaitsOneDayAfterDeletion() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser b = signUp();
        TestUser c = signUp();
        PurgeSetup.endedAccount(a, "1초 늦게 지운 계정의 책");
        PurgeSetup.endedAccount(b, "지우지 않은 계정의 책");
        PurgeSetup.endedAccount(c, "먼저 지운 계정의 책");
        long aId = rows.internalId(a.id());
        long bId = rows.internalId(b.id());
        long cId = rows.internalId(c.id());

        PurgeSetup.deleteAccount(c);
        clock().advance(Duration.ofSeconds(1));
        PurgeSetup.deleteAccount(a);
        clock().advance(Duration.ofDays(1).minusSeconds(1));

        purges.purge();

        assertThat(rows.counts(cId))
                .as("C")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
        assertThat(rows.count(aId, "users")).isEqualTo(1);
        assertThat(rows.count(aId, "books")).isEqualTo(1);
        assertThat(rows.count(bId, "users")).isEqualTo(1);
        assertThat(rows.count(bId, "books")).isEqualTo(1);

        clock().advance(Duration.ofSeconds(1));
        purges.purge();

        assertThat(rows.counts(aId))
                .as("A")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
        assertThat(rows.count(bId, "users")).isEqualTo(1);
        assertThat(rows.count(bId, "books")).isEqualTo(1);
    }
}
