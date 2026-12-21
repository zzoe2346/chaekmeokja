package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.Concurrently;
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

/**
 * P-DATA-01 서버가 여러 대여도 한 계정은 한 서버만 지운다: {@code users} 행 {@code FOR UPDATE SKIP LOCKED}.
 * 다른 서버는 다른 연결로 잡은 행({@link PurgeRows#lockUser})과
 * 같은 JVM의 두 스레드({@link Concurrently})로 흉내 낸다.
 */
class PData01PurgeLockTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "P-DATA-01 V6 다른 연결이 A의 users 행을 FOR UPDATE로 잡은 채 purge() → 기다리지 않고 5초 안에 끝남, C는 지워짐, A는 그대로 / 놓고 purge() → A도 지워짐")
    void lockedAccountIsSkipped() throws Exception {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser c = signUp();
        PurgeSetup.endedAccount(a, "다른 서버가 잡은 계정의 책");
        PurgeSetup.endedAccount(c, "이 서버가 지울 계정의 책");
        long aId = rows.internalId(a.id());
        long cId = rows.internalId(c.id());
        PurgeSetup.deleteAccount(a);
        PurgeSetup.deleteAccount(c);
        clock().advance(Duration.ofDays(1));

        try (PurgeRows.HeldLock held = rows.lockUser(aId)) {
            CompletableFuture.runAsync(purges::purge).get(5, TimeUnit.SECONDS);

            assertThat(rows.counts(cId))
                    .as("C")
                    .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
            assertThat(rows.count(aId, "users")).isEqualTo(1);
            assertThat(rows.count(aId, "books")).isEqualTo(1);
        }

        purges.purge();

        assertThat(rows.counts(aId))
                .as("A")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
    }

    @Test
    @DisplayName(
            "P-DATA-01 V6 지운 계정 셋에서 purge()를 두 스레드로 동시에 → 둘 다 예외 없음, 세 계정 모두 지워짐, 각 사진 키가 storage_deletions에 정확히 한 줄")
    void concurrentPurgesDeleteEachAccountOnce() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        List<Long> ids = new ArrayList<>();
        List<String> keys = new ArrayList<>();
        for (int i = 0; i < 3; i++) {
            TestUser user = signUp();
            PurgeSetup.endedAccount(user, "동시에 지울 계정의 책");
            long id = rows.internalId(user.id());
            ids.add(id);
            keys.addAll(rows.owned(id).storageKeys());
            PurgeSetup.deleteAccount(user);
        }
        assertThat(keys).as("준비: 계정마다 사진 1장").hasSize(3);
        clock().advance(Duration.ofDays(1));

        List<Throwable> failures = Concurrently.run(2, i -> {
            try {
                purges.purge();
                return null;
            } catch (RuntimeException e) {
                return e;
            }
        });

        assertThat(failures).containsOnlyNulls();
        for (long id : ids) {
            assertThat(rows.counts(id))
                    .as("계정 " + id)
                    .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
        }
        assertThat(keys)
                .allSatisfy(key -> assertThat(rows.deletionsOf(key)).as(key).isEqualTo(1));
    }
}
