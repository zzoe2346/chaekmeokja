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
 * [위험: 중복] 같은 완료 이벤트가 다시 와도("같은 ReviewCompleted"는 그 완료가 남긴 {@code HighlightsConfirmed} 기록을
 * 다시 보내는 것으로 읽는다) {@code queued} 작업은 문장마다 하나다
 * (ADR 0013 "받는 쪽은 멱등하게").
 * 다시 보내기는 끝난 기록 줄을 끝나지 않은 것으로 되돌린 뒤 Modulith의 다시 보내기로 만든다({@link My04EmbedRows}).
 */
class My04EmbedResendTest extends AcceptanceTest {

    private static final Duration WAIT = Duration.ofSeconds(10);

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("MY-04 V28 같은 ReviewCompleted를 다시 보냄 → 작업은 문장마다 1개 그대로")
    void resentEventKeepsOneJobPerSentence() {
        WorkerResults worker = new WorkerResults(dataSource);
        My04EmbedRows rows = new My04EmbedRows(dataSource);
        TestUser user = signUp();
        Ready ready = My04EmbedSetup.readyToComplete(
                user, worker, "두 번 받은 책", List.of("다시 와도 하나인 첫 문장", "다시 와도 하나인 둘째 문장", "다시 와도 하나인 셋째 문장"), List.of());

        expectJson(My04EmbedSetup.complete(user, ready.sessionId()), 200);
        Set<Long> confirmed = rows.highlightIds(ready.sessionId(), "confirmed");

        // 처음 받음: 작업 3개, 기록 줄 완료
        Awaitility.await().atMost(WAIT).pollInterval(Duration.ofMillis(200)).untilAsserted(() -> {
            assertThat(rows.embedJobs(ready.sessionId()))
                    .extracting(Job::highlightId)
                    .containsExactlyInAnyOrderElementsOf(confirmed);
            assertThat(rows.highlightPublications(ready.sessionId()))
                    .singleElement()
                    .satisfies(p -> assertThat(p.completionDate()).isNotNull());
        });
        UUID publicationId =
                rows.highlightPublications(ready.sessionId()).get(0).id();

        // 같은 이벤트를 다시 보낸다
        rows.reopen(publicationId);
        My04EmbedRows.resubmit(context, Set.of(publicationId));

        // 대조: 다시 보낸 이벤트를 리스너가 받아 줄이 다시 끝났다
        Awaitility.await()
                .atMost(WAIT)
                .pollInterval(Duration.ofMillis(200))
                .untilAsserted(() -> assertThat(rows.highlightPublications(ready.sessionId()))
                        .singleElement()
                        .extracting(Publication::completionDate)
                        .isNotNull());

        List<Job> jobs = rows.embedJobs(ready.sessionId());
        assertThat(jobs).hasSize(3);
        assertThat(jobs).extracting(Job::highlightId).containsExactlyInAnyOrderElementsOf(confirmed);
        assertThat(jobs).allSatisfy(job -> assertThat(job.status()).isEqualTo("queued"));
    }
}
