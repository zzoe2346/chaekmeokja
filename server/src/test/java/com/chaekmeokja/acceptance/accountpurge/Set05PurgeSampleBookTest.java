package com.chaekmeokja.acceptance.accountpurge;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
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
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * SET-05 온보딩 예시 책을 받은 계정도 완전히 지워진다. {@code sample_books}가 사용자 행을 가리키므로 지우지 않으면 사용자 행 삭제가 막힌다.
 */
class Set05PurgeSampleBookTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("예시 책을 받은 계정을 지우고 완전 삭제가 돎 → 사용자·예시 책 행 없음 / 지우지 않은 계정의 행은 남음")
    void purgedAccountWithSampleBook() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        JdbcTemplate jdbc = new JdbcTemplate(dataSource);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser b = signUp();
        expectJson(a.api().post().uri("/onboarding/sample-book").exchange(), 200);
        expectJson(b.api().post().uri("/onboarding/sample-book").exchange(), 200);
        long aId = rows.internalId(a.id());
        long bId = rows.internalId(b.id());
        PurgeSetup.deleteAccount(a);

        clock().advance(Duration.ofDays(7));
        purges.purge();

        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE id = ?", Long.class, aId))
                .isZero();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM sample_books WHERE user_id = ?", Long.class, aId))
                .isZero();
        // 대조: 지우지 않은 B
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE id = ?", Long.class, bId))
                .isOne();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM sample_books WHERE user_id = ?", Long.class, bId))
                .isOne();
    }
}
