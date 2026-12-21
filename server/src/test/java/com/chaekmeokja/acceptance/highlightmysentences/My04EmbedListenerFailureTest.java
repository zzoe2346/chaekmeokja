package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.My04EmbedRows.Job;
import com.chaekmeokja.acceptance.highlightmysentences.My04EmbedRows.Publication;
import com.chaekmeokja.acceptance.highlightmysentences.My04EmbedSetup.Ready;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import javax.sql.DataSource;
import org.awaitility.Awaitility;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * [위험: 작업유실] 리스너가 실패해도 {@code event_publication}에 끝나지 않은 줄이 남아, 다시 보내면 작업이 생긴다
 * (ADR 0013). 실패는 이 사용자의
 * {@code embed_highlight} 넣기를 막는 트리거로 낸다({@link My04EmbedRows#blockEmbedJobs}).
 */
class My04EmbedListenerFailureTest extends AcceptanceTest {

    private static final Duration WAIT = Duration.ofSeconds(10);

    /** 작업이 "없다"고 보기 전에 리스너가 돌 만큼 기다리는 시간 */
    private static final Duration SETTLE = Duration.ofSeconds(3);

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("MY-04 V29 리스너가 실패함(JobQueue가 예외) → event_publication에 끝나지 않은 줄이 남음, 작업 0개 / 다시 보내기 → 작업 3개, 줄 완료")
    void failedListenerIsResent() throws InterruptedException {
        WorkerResults worker = new WorkerResults(dataSource);
        My04EmbedRows rows = new My04EmbedRows(dataSource);
        TestUser user = signUp();
        Ready ready = My04EmbedSetup.readyToComplete(
                user, worker, "작업을 잃으면 안 되는 책", List.of("잃지 않을 첫 문장", "잃지 않을 둘째 문장", "잃지 않을 셋째 문장"), List.of());

        String trigger = rows.blockEmbedJobs(ready.sessionId());
        UUID publicationId;
        try {
            expectJson(My04EmbedSetup.complete(user, ready.sessionId()), 200);

            // 리스너가 돌아 실패할 때까지 기다린다: 줄이 실패로 기록되거나, 그만큼 지날 때까지
            rows.awaitHighlightFailure(ready.sessionId(), WAIT);
            Awaitility.await()
                    .during(SETTLE)
                    .atMost(SETTLE.plus(WAIT))
                    .pollInterval(Duration.ofMillis(200))
                    .untilAsserted(() -> {
                        assertThat(rows.highlightPublications(ready.sessionId()))
                                .singleElement()
                                .extracting(Publication::completionDate)
                                .isNull();
                        assertThat(rows.embedJobs(ready.sessionId())).isEmpty();
                    });
            publicationId = rows.highlightPublications(ready.sessionId()).get(0).id();
        } finally {
            rows.unblock(trigger);
        }

        My04EmbedRows.resubmit(context, Set.of(publicationId));

        Set<Long> confirmed = rows.highlightIds(ready.sessionId(), "confirmed");
        Awaitility.await().atMost(WAIT).pollInterval(Duration.ofMillis(200)).untilAsserted(() -> {
            List<Job> jobs = rows.embedJobs(ready.sessionId());
            assertThat(jobs).hasSize(3);
            assertThat(jobs).extracting(Job::highlightId).containsExactlyInAnyOrderElementsOf(confirmed);
            assertThat(jobs).allSatisfy(job -> assertThat(job.status()).isEqualTo("queued"));
            assertThat(rows.highlightPublications(ready.sessionId()))
                    .singleElement()
                    .extracting(Publication::completionDate)
                    .isNotNull();
        });
    }
}
