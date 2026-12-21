package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import org.springframework.core.env.Environment;
import org.springframework.test.context.TestPropertySource;

/**
 * P-DATA-01 다른 서버가 잡은 계정은 건너뛰고, 한 번의 {@code purge()}가 그 뒤 묶음까지 끝까지 지운다. 다른 서버는 다른 연결로 잡은 행({@link PurgeRows#lockUser})으로 흉내 낸다.
 * <p>
 * {@link PData01PurgeUntilDoneTest}의 컨텍스트(연결 풀 1)를 함께 쓰지 못한다. 잡은 행이 풀의 하나뿐인 연결을 쥐어 {@code purge()}가 연결을 얻지
 * 못하기 때문이다. 그래서 컨텍스트가 하나 더 뜨고, 풀은 잡는 연결과 쓰는 연결 둘만 둔다(캐시된 컨텍스트마다 풀을 잡고 있다).
 */
@TestPropertySource(
        properties = {
            "chaekmeokja.account-purge.batch-size=2",
            "spring.datasource.hikari.maximum-pool-size=2",
            "spring.datasource.hikari.minimum-idle=0",
            "spring.datasource.hikari.idle-timeout=10000"
        })
class PData01PurgeUntilDoneLockTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "P-DATA-01 V7 batch-size=2로 지울 차례가 된 계정 A·B·C·D(지운 순)에서 다른 연결이 A의 users 행을 FOR UPDATE로 잡은 채 purge() → 5초 안에 끝남, B·C·D의 users 행 0, A는 남음 / 놓고 purge() → A도 0")
    void lockedAccountIsSkippedAndLaterBatchesPurged() throws Exception {
        assertThat(environment.getProperty("chaekmeokja.account-purge.batch-size"))
                .as("준비: 이 컨텍스트의 설정")
                .isEqualTo("2");
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        List<Long> ids = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            TestUser user = signUp();
            PurgeSetup.endedAccount(user, (i + 1) + "번째로 지운 계정의 책");
            ids.add(rows.internalId(user.id()));
            PurgeSetup.deleteAccount(user);
            clock().advance(Duration.ofSeconds(1));
        }
        clock().advance(Duration.ofDays(1));
        long aId = ids.get(0);
        long bId = ids.get(1);
        long cId = ids.get(2);
        long dId = ids.get(3);

        try (PurgeRows.HeldLock held = rows.lockUser(aId)) {
            CompletableFuture.runAsync(purges::purge).get(5, TimeUnit.SECONDS);

            assertThat(rows.count(bId, "users")).as("B").isZero();
            assertThat(rows.count(cId, "users")).as("C").isZero();
            assertThat(rows.count(dId, "users")).as("D").isZero();
            assertThat(rows.count(aId, "users")).as("A").isEqualTo(1);
        }

        purges.purge();

        assertThat(rows.count(aId, "users")).as("A").isZero();
    }
}
