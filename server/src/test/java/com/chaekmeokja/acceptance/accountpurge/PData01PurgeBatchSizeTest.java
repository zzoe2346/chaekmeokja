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
import org.springframework.core.env.Environment;
import org.springframework.test.context.TestPropertySource;

/**
 * P-DATA-01 {@code purge()} 한 번은 지운 순으로 {@code batch-size}개까지만 지운다.
 * <p>
 * 설정이 달라 스프링 컨텍스트가 하나 더 뜬다. 이 설정을 쓰는 클래스는 이것뿐이다. 캐시된 컨텍스트마다 연결 풀을 잡고 있어 풀을 작게 두고 쉬는 연결을 남기지 않는다
 * (합이 테스트 DB 상한 100을 넘으면 뒤 테스트가 연결을 못 얻는다). 예약 작업은 {@code AcceptanceTest}가 끈 그대로다.
 */
@TestPropertySource(
        properties = {
            "chaekmeokja.account-purge.batch-size=2",
            "spring.datasource.hikari.maximum-pool-size=1",
            "spring.datasource.hikari.minimum-idle=0",
            "spring.datasource.hikari.idle-timeout=10000"
        })
class PData01PurgeBatchSizeTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "P-DATA-01 V11 batch-size=2로 지운 계정 셋(지운 순 A·B·C)에서 purge() 한 번 → A·B만 지워지고 C의 users 행 남음 / 다시 purge() → C도 없음")
    void onePurgeTakesOneBatch() {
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
        PurgeSetup.endedAccount(a, "첫째로 지운 계정의 책");
        PurgeSetup.endedAccount(b, "둘째로 지운 계정의 책");
        PurgeSetup.endedAccount(c, "셋째로 지운 계정의 책");
        long aId = rows.internalId(a.id());
        long bId = rows.internalId(b.id());
        long cId = rows.internalId(c.id());
        PurgeSetup.deleteAccount(a);
        clock().advance(Duration.ofSeconds(1));
        PurgeSetup.deleteAccount(b);
        clock().advance(Duration.ofSeconds(1));
        PurgeSetup.deleteAccount(c);
        // 첫 purge()는 B가 지운 지 꼭 1일인 때. C는 1초 모자라 아직 지울 차례가 아니다.
        // purge() 한 번이 지울 차례인 계정을 끝까지 지워도 이 테스트는 같은 판정을 낸다
        clock().advance(Duration.ofDays(1).minusSeconds(1));

        purges.purge();

        assertThat(rows.count(aId, "users")).isZero();
        assertThat(rows.count(bId, "users")).isZero();
        assertThat(rows.count(cId, "users")).isEqualTo(1);

        clock().advance(Duration.ofSeconds(1));
        purges.purge();

        assertThat(rows.count(cId, "users")).isZero();
    }
}
