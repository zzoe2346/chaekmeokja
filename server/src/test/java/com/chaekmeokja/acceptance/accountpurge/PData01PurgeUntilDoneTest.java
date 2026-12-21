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
 * P-DATA-01 {@code purge()} 한 번은 지울 차례가 된 계정을 {@code batch-size}개씩 골라 더 고를 것이 없을 때까지 지운다. 지우지 못한 계정은 남고
 * 다른 계정은 지워진다.
 * <p>
 * 설정은 {@link PData01PurgeBatchSizeTest}와 글자까지 같게 두어 그 컨텍스트를 함께 쓴다(컨텍스트를 늘리지
 * 않는다. 캐시된 컨텍스트마다 연결 풀과 힙을 잡는다). 예약 작업은 {@code AcceptanceTest}가 끈 그대로다.
 */
@TestPropertySource(
        properties = {
            "chaekmeokja.account-purge.batch-size=2",
            "spring.datasource.hikari.maximum-pool-size=1",
            "spring.datasource.hikari.minimum-idle=0",
            "spring.datasource.hikari.idle-timeout=10000"
        })
class PData01PurgeUntilDoneTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "P-DATA-01 V1 batch-size=2로 지울 차례가 된 계정 셋(A·B·C)과 지운 지 1일이 안 된 D에서 purge() 한 번 → A·B·C의 users 행 0, D의 users 행과 책은 남음 / 지울 차례가 된 계정 넷(두 번째 묶음이 꼭 차고 세 번째가 빔)에서 purge() 한 번 → 넷 모두 users 행 0")
    void onePurgeTakesEveryBatch() {
        assertThat(environment.getProperty("chaekmeokja.account-purge.batch-size"))
                .as("준비: 이 컨텍스트의 설정")
                .isEqualTo("2");
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser b = signUp();
        TestUser c = signUp();
        TestUser d = signUp();
        PurgeSetup.endedAccount(a, "첫째로 지운 계정의 책");
        PurgeSetup.endedAccount(b, "둘째로 지운 계정의 책");
        PurgeSetup.endedAccount(c, "셋째로 지운 계정의 책");
        PurgeSetup.endedAccount(d, "아직 기다리는 계정의 책");
        long aId = rows.internalId(a.id());
        long bId = rows.internalId(b.id());
        long cId = rows.internalId(c.id());
        long dId = rows.internalId(d.id());
        PurgeSetup.deleteAccount(a);
        clock().advance(Duration.ofSeconds(1));
        PurgeSetup.deleteAccount(b);
        clock().advance(Duration.ofSeconds(1));
        PurgeSetup.deleteAccount(c);
        clock().advance(Duration.ofHours(12));
        PurgeSetup.deleteAccount(refreshed(d));
        clock().advance(Duration.ofHours(12));

        purges.purge();

        assertThat(rows.count(aId, "users")).as("A").isZero();
        assertThat(rows.count(bId, "users")).as("B").isZero();
        assertThat(rows.count(cId, "users")).as("C").isZero();
        assertThat(rows.count(dId, "users")).as("D").isEqualTo(1);
        assertThat(rows.count(dId, "books")).as("D의 책").isEqualTo(1);

        // 둘째 장면: 새 시각에서 D까지 비운 뒤, 묶음 크기의 꼭 두 배인 넷
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());
        List<Long> four = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            TestUser user = signUp();
            PurgeSetup.endedAccount(user, "넷 가운데 하나인 계정의 책");
            four.add(rows.internalId(user.id()));
            PurgeSetup.deleteAccount(user);
            clock().advance(Duration.ofSeconds(1));
        }
        clock().advance(Duration.ofDays(1));

        purges.purge();

        for (long id : four) {
            assertThat(rows.count(id, "users")).as("계정 " + id).isZero();
        }
    }

    @Test
    @DisplayName(
            "P-DATA-01 V2 batch-size=2로 지울 차례가 된 계정 다섯 중 앞 셋(A·B·C)의 reading_sessions 삭제가 실패하게 하고 purge() 한 번 → 10초 안에 끝남, D·E의 users 행 0, A·B·C의 users 행은 남음 / 트리거를 지우고 purge() → A·B·C도 0")
    void failedAccountsAreSkippedAndTheRestPurged() throws Exception {
        assertThat(environment.getProperty("chaekmeokja.account-purge.batch-size"))
                .as("준비: 이 컨텍스트의 설정")
                .isEqualTo("2");
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        List<Long> ids = new ArrayList<>();
        for (int i = 0; i < 5; i++) {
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
        long eId = ids.get(4);

        try (PurgeRows.Blocker blockA = rows.blockSessionDelete(aId);
                PurgeRows.Blocker blockB = rows.blockSessionDelete(bId);
                PurgeRows.Blocker blockC = rows.blockSessionDelete(cId)) {
            CompletableFuture.runAsync(purges::purge).get(10, TimeUnit.SECONDS);

            assertThat(rows.count(dId, "users")).as("D").isZero();
            assertThat(rows.count(eId, "users")).as("E").isZero();
            assertThat(rows.count(aId, "users")).as("A").isEqualTo(1);
            assertThat(rows.count(bId, "users")).as("B").isEqualTo(1);
            assertThat(rows.count(cId, "users")).as("C").isEqualTo(1);
        }

        purges.purge();

        assertThat(rows.count(aId, "users")).as("A").isZero();
        assertThat(rows.count(bId, "users")).as("B").isZero();
        assertThat(rows.count(cId, "users")).as("C").isZero();
    }
}
