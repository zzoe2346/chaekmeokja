package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.My04EmbedRows.Job;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.List;
import javax.sql.DataSource;
import org.awaitility.Awaitility;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * [위험: 작업유실] 완료가 409로 끝나면 이벤트도 기록도 작업도 없다(ADR 0013 "같은 트랜잭션에서 이벤트를 내고 기록에 함께 남긴다"). 분석 중인 사진으로 {@code REVIEW_NOT_READY}를
 * 만든다(review-look-back REV-01 V28과 같은 방법).
 */
class My04EmbedNotReadyTest extends AcceptanceTest {

    private static final Duration WAIT = Duration.ofSeconds(10);

    /** 작업·줄이 "없다"고 보기 전에 리스너가 돌 만큼 기다리는 시간 */
    private static final Duration SETTLE = Duration.ofSeconds(3);

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-04 V30 완료가 409 REVIEW_NOT_READY로 끝남 → 작업 0개, event_publication 줄 없음")
    void notReadyCompletionLeavesNothing() {
        WorkerResults worker = new WorkerResults(dataSource);
        My04EmbedRows rows = new My04EmbedRows(dataSource);
        TestUser user = signUp();

        // 사진 두 장: 한 장은 ready로 문장을 골라 두고, 다른 한 장은 아직 분석 중
        String sessionId = My04EmbedSetup.startSession(user, MySentenceSetup.addBook(user, "분석이 덜 끝난 책"));
        String readyPhoto = My04EmbedSetup.registerPhoto(user, sessionId, 1);
        String analyzingPhoto = My04EmbedSetup.registerPhoto(user, sessionId, 2);
        My04EmbedSetup.endSession(user, sessionId);
        List<String> selected = List.of("기다리는 첫 문장", "기다리는 둘째 문장", "기다리는 셋째 문장");
        My04EmbedSetup.writeAndDraft(user, worker, sessionId, readyPhoto, selected, List.of());
        worker.status(analyzingPhoto, "processing");

        expectError(My04EmbedSetup.complete(user, sessionId), 409, "REVIEW_NOT_READY");

        Awaitility.await()
                .during(SETTLE)
                .atMost(SETTLE.plus(WAIT))
                .pollInterval(Duration.ofMillis(200))
                .untilAsserted(() -> {
                    assertThat(rows.embedJobs(sessionId)).isEmpty();
                    assertThat(rows.publications(sessionId)).isEmpty();
                });

        // 대조: 분석이 끝나 완료가 200이면 작업 3개와 기록 줄이 생긴다
        worker.finish(analyzingPhoto, "ready", List.of());
        expectJson(My04EmbedSetup.complete(user, sessionId), 200);
        Awaitility.await().atMost(WAIT).pollInterval(Duration.ofMillis(200)).untilAsserted(() -> {
            assertThat(rows.embedJobs(sessionId))
                    .extracting(Job::highlightId)
                    .containsExactlyInAnyOrderElementsOf(rows.highlightIds(sessionId, "confirmed"))
                    .hasSize(3);
            assertThat(rows.highlightPublications(sessionId)).hasSize(1);
        });
    }
}
