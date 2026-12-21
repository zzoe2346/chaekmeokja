package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.My04EmbedRows.Job;
import com.chaekmeokja.acceptance.highlightmysentences.My04EmbedSetup.Ready;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.List;
import java.util.Set;
import javax.sql.DataSource;
import org.awaitility.Awaitility;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * MY-04 되짚어 보기를 마치면 {@code confirmed} 문장마다 {@code embed_highlight} 작업이 등록된다. 리스너는 커밋 뒤에 돌아 비동기일 수 있어 기다려 본다.
 */
class My04EmbedOnReviewTest extends AcceptanceTest {

    private static final Duration WAIT = Duration.ofSeconds(10);

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-04 V27 되짚어 보기 완료(confirmed 3, dismissed 2) → 커밋 뒤 embed_highlight queued 작업 3개, 각 highlight_id가 confirmed 문장, image_id null")
    void completionQueuesOneJobPerConfirmed() {
        WorkerResults worker = new WorkerResults(dataSource);
        My04EmbedRows rows = new My04EmbedRows(dataSource);
        TestUser user = signUp();
        Ready ready = My04EmbedSetup.readyToComplete(
                user,
                worker,
                "임베딩할 책",
                List.of("첫째로 고른 문장", "둘째로 고른 문장", "셋째로 고른 문장"),
                List.of("고르지 않은 첫 표시", "고르지 않은 둘째 표시"));

        expectJson(My04EmbedSetup.complete(user, ready.sessionId()), 200);

        Set<Long> confirmed = rows.highlightIds(ready.sessionId(), "confirmed");
        Set<Long> dismissed = rows.highlightIds(ready.sessionId(), "dismissed");
        assertThat(confirmed).hasSize(3);
        // 대조: dismissed 행도 있지만 작업은 생기지 않는다
        assertThat(dismissed).hasSize(2);

        Awaitility.await().atMost(WAIT).pollInterval(Duration.ofMillis(200)).untilAsserted(() -> {
            List<Job> jobs = rows.embedJobs(ready.sessionId());
            assertThat(jobs).hasSize(3);
            assertThat(jobs)
                    .extracting(Job::highlightId)
                    .containsExactlyInAnyOrderElementsOf(confirmed)
                    .doesNotContainAnyElementsOf(dismissed);
            assertThat(jobs).allSatisfy(job -> {
                assertThat(job.status()).isEqualTo("queued");
                assertThat(job.imageId()).isNull();
            });
        });
    }
}
