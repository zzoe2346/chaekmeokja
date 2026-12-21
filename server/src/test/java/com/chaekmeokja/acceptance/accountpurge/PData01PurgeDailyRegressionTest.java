package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * P-DATA-01 {@code purge()}가 하루 한 번 끝까지 돌게 바뀐 뒤에도 계정 삭제의 핵심 판정이
 * 그대로다: 지운 계정은 모든 표의 행이 없어지고 지우지 않은 계정은 그대로,
 * 한 계정의 삭제가 실패하면 그 계정만 그대로 남고 다른 계정은 지워진다. 기본 {@code AcceptanceTest} 컨텍스트를 그대로 쓴다.
 */
class PData01PurgeDailyRegressionTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "P-DATA-01 V6 모든 표에 행이 있는 계정 A를 지우고 1일 뒤 purge() → A의 users 행 0, 지우는 곳 표마다 A 행 0 / 지우지 않은 B는 표마다 행 수 그대로")
    void purgeStillRemovesEveryRowOfDeletedAccount() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        WorkerResults worker = new WorkerResults(dataSource);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser b = signUp();
        PurgeSetup.fullAccount(a, worker, rows, "하루 한 번 지울 계정의 책", clock().now());
        PurgeSetup.fullAccount(b, worker, rows, "하루 한 번에도 남을 계정의 책", clock().now());
        long aId = rows.internalId(a.id());
        long bId = rows.internalId(b.id());
        assertThat(rows.counts(aId))
                .as("준비: A는 모든 표에 행이 있다")
                .allSatisfy((table, n) -> assertThat(n).as(table).isPositive());
        assertThat(rows.counts(bId))
                .as("준비: B도 같은 데이터")
                .allSatisfy((table, n) -> assertThat(n).as(table).isPositive());
        PurgeRows.Owned aOwned = rows.owned(aId);
        PurgeSetup.deleteAccount(a);
        Map<String, Long> bBefore = rows.counts(bId);

        clock().advance(Duration.ofDays(1));
        purges.purge();

        assertThat(rows.counts(aId))
                .as("A")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
        assertThat(rows.countIn("page_sentences", "image_id", aOwned.imageIds()))
                .isZero();
        assertThat(rows.countIn("review_drafts", "image_id", aOwned.imageIds())).isZero();
        assertThat(rows.countIn("processing_jobs", "id", aOwned.jobIds())).isZero();
        // 대조: 지우지 않은 B
        assertThat(rows.counts(bId)).isEqualTo(bBefore);
    }

    @Test
    @DisplayName(
            "P-DATA-01 V6 A의 reading_sessions 삭제가 실패하게 하고 purge() → A의 users·books·reading_sessions·page_images 행 수 그대로, C는 모두 지워짐 / 트리거를 지우고 다시 purge() → A도 모두 지워짐")
    void failedAccountStillRolledBackOthersPurged() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser c = signUp();
        PurgeSetup.endedAccount(a, "하루 한 번 지우다 실패할 계정의 책");
        PurgeSetup.endedAccount(c, "하루 한 번 지워질 계정의 책");
        long aId = rows.internalId(a.id());
        long cId = rows.internalId(c.id());
        PurgeSetup.deleteAccount(a);
        PurgeSetup.deleteAccount(c);
        clock().advance(Duration.ofDays(1));
        long books = rows.count(aId, "books");
        long sessions = rows.count(aId, "reading_sessions");
        long photos = rows.count(aId, "page_images");
        assertThat(books).as("준비: A의 책").isEqualTo(1);
        assertThat(sessions).as("준비: A의 세션").isEqualTo(1);
        assertThat(photos).as("준비: A의 사진").isEqualTo(1);

        try (PurgeRows.Blocker blocker = rows.blockSessionDelete(aId)) {
            purges.purge();
        }

        assertThat(rows.count(aId, "users")).isEqualTo(1);
        assertThat(rows.count(aId, "books")).isEqualTo(books);
        assertThat(rows.count(aId, "reading_sessions")).isEqualTo(sessions);
        assertThat(rows.count(aId, "page_images")).isEqualTo(photos);
        assertThat(rows.counts(cId))
                .as("C")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());

        purges.purge();

        assertThat(rows.counts(aId))
                .as("A")
                .allSatisfy((table, n) -> assertThat(n).as(table).isZero());
    }
}
