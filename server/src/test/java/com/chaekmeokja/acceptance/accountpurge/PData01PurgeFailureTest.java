package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * P-DATA-01 한 계정을 지우다 실패하면 그 계정의 행은 모두 그대로이고 다음 실행에서 지워진다. 다른 계정은 영향받지 않는다. 실패는 테스트 DB 트리거로 만든다({@link PurgeRows#blockSessionDelete}).
 */
class PData01PurgeFailureTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "P-DATA-01 V5 A의 reading_sessions 삭제가 실패하게 하고 purge() → A의 users·books·reading_sessions·page_images 행 수와 storage_deletions의 A 사진 키 0줄이 그대로, C는 모두 지워짐 / 트리거를 지우고 다시 purge() → A도 모두 지워짐")
    void failedAccountIsRolledBackAndRetried() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser c = signUp();
        PurgeSetup.endedAccount(a, "지우다 실패할 계정의 책");
        PurgeSetup.endedAccount(c, "지워질 계정의 책");
        long aId = rows.internalId(a.id());
        long cId = rows.internalId(c.id());
        List<String> aKeys = rows.owned(aId).storageKeys();
        PurgeSetup.deleteAccount(a);
        PurgeSetup.deleteAccount(c);
        clock().advance(Duration.ofDays(1));
        long users = rows.count(aId, "users");
        long books = rows.count(aId, "books");
        long sessions = rows.count(aId, "reading_sessions");
        long photos = rows.count(aId, "page_images");
        assertThat(aKeys).as("준비: A의 사진 키").hasSize(1);
        assertThat(rows.deletionsOf(aKeys.getFirst()))
                .as("준비: 지우기 전 storage_deletions에 없음")
                .isZero();

        try (PurgeRows.Blocker blocker = rows.blockSessionDelete(aId)) {
            purges.purge();
        }

        assertThat(rows.count(aId, "users")).isEqualTo(users).isEqualTo(1);
        assertThat(rows.count(aId, "books")).isEqualTo(books);
        assertThat(rows.count(aId, "reading_sessions")).isEqualTo(sessions);
        assertThat(rows.count(aId, "page_images")).isEqualTo(photos);
        assertThat(rows.deletionsOf(aKeys.getFirst())).isZero();
        assertThat(rows.counts(cId))
                .as("C")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());

        purges.purge();

        assertThat(rows.counts(aId))
                .as("A")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
    }
}
