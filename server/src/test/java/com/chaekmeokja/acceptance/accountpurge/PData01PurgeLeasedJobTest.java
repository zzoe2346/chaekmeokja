package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * P-DATA-01 워커가 임대 중인 작업이 있어도 지운다. 워커의 쓰기는 행이 없어 0행이 되고 버려진다(ADR 0011·0012,
 * 워커, V12). 임대는 워커가 쓰는 상태라 DB로 만든다({@link PurgeRows#leaseAnalyzeJob}).
 */
class PData01PurgeLeasedJobTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "P-DATA-01 V12 지운 계정 A의 analyze_photo 작업이 processing(locked_until 미래)이고 embed_highlight 작업이 queued인 채로 purge() → A의 processing_jobs 0행, users 행 0 / 지우지 않은 B의 processing 작업은 그대로")
    void leasedJobsDoNotBlockPurge() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        WorkerResults worker = new WorkerResults(dataSource);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser b = signUp();
        PurgeSetup.Full aAccount = PurgeSetup.fullAccount(a, worker, rows, "작업 중에 지운 계정의 책", clock().now());
        PurgeSetup.Full bAccount = PurgeSetup.fullAccount(b, worker, rows, "작업이 남을 계정의 책", clock().now());
        long aId = rows.internalId(a.id());
        long bId = rows.internalId(b.id());
        PurgeSetup.deleteAccount(a);
        clock().advance(Duration.ofDays(1));

        Instant lockedUntil = clock().now().plus(Duration.ofMinutes(10));
        rows.leaseAnalyzeJob(aAccount.photoIds().getFirst(), clock().now(), lockedUntil);
        long bJob = rows.leaseAnalyzeJob(bAccount.photoIds().getFirst(), clock().now(), lockedUntil);
        assertThat(rows.queuedEmbedJobs(aId))
                .as("준비: A의 embed_highlight queued")
                .isPositive();
        List<Long> aJobs = rows.owned(aId).jobIds();

        purges.purge();

        assertThat(rows.countIn("processing_jobs", "id", aJobs)).isZero();
        assertThat(rows.count(aId, "processing_jobs")).isZero();
        assertThat(rows.count(aId, "users")).isZero();
        // 대조: 지우지 않은 B의 임대 중인 작업
        List<Map<String, Object>> job = rows.job(bJob);
        assertThat(job).hasSize(1);
        assertThat(job.getFirst().get("status")).isEqualTo("processing");
        assertThat(((Timestamp) job.getFirst().get("locked_until")).toInstant()).isEqualTo(lockedUntil);
        assertThat(rows.count(bId, "users")).isEqualTo(1);
    }
}
