package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.My05EditRequests.edit;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.sql.Timestamp;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * MY-05·MY-04 고침과 임베딩 작업: 문장마다 {@code queued} 하나, 동시 고침에도 버전은 모두 오르고, 워커는 읽은 버전이 그대로인
 * 지우지 않은 문장에만 쓴다.
 */
class My05EditEmbedJobTest extends AcceptanceTest {

    /** 동시 고침을 겨루는 판 수. 판마다 다른 문장(작업이 아직 없는)으로 겨룬다 */
    private static final int ROUNDS = 5;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V37 queued 작업이 있는 채로 두 번 더 고침 → queued 작업 1개, text_version 3")
    void queuedJobStaysSingle() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "작업 쌓일 책"), Page.of("작업이 기다리는 문장"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String id = rows.confirmed(c.sessionId(), "작업이 기다리는 문장");
        long internal = rows.internalId(id);
        // 되짚어 보기 완료가 넣은 작업(그 리스너는 다음 단위)이 아직 queued인 상태
        edits.insertQueuedEmbedJob(internal, Timestamp.from(clock().now()));
        assertThat(edits.textVersion(internal)).isEqualTo(1);
        assertThat(edits.queuedEmbedJobs(internal)).isEqualTo(1);

        expectJson(edit(user, id, "처음 고친 글", "manual"), 200);
        expectJson(edit(user, id, "다시 고친 글", "manual"), 200);

        assertThat(edits.queuedEmbedJobs(internal)).isEqualTo(1);
        assertThat(edits.embedJobs(internal)).isEqualTo(1);
        assertThat(edits.textVersion(internal)).isEqualTo(3);
        assertThat(edits.editedText(internal)).isEqualTo("다시 고친 글");
    }

    @Test
    @DisplayName("MY-05 V38 다른 글로 PATCH 두 개를 동시에 → 둘 다 200, text_version = 처음 + 2, queued 작업 1개, edited_text는 두 글 중 하나")
    void concurrentEditsBothCount() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        List<String> originals = new ArrayList<>();
        for (int round = 0; round < ROUNDS; round++) {
            originals.add("동시에 고칠 문장 " + round);
        }
        Completed c =
                MySentenceSetup.complete(user, worker, MySentenceSetup.addBook(user, "동시에 고칠 책"), Page.of(originals));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());

        for (int round = 0; round < ROUNDS; round++) {
            String id = rows.confirmed(c.sessionId(), originals.get(round));
            long internal = rows.internalId(id);
            int first = edits.textVersion(internal);
            assertThat(edits.embedJobs(internal)).isZero();
            List<String> texts = List.of("첫째 손이 고친 글 " + round, "둘째 손이 고친 글 " + round);

            List<ApiResponse> responses =
                    Concurrently.run(2, i -> ApiResponse.of(edit(user, id, texts.get(i), "manual")));

            String at = round + 1 + "번째 판";
            assertThat(responses).extracting(ApiResponse::status).as(at).containsExactly(200, 200);
            assertThat(edits.textVersion(internal)).as(at).isEqualTo(first + 2);
            assertThat(edits.queuedEmbedJobs(internal)).as(at).isEqualTo(1);
            assertThat(edits.editedText(internal)).as(at).isIn(texts);
        }
    }

    @Test
    @DisplayName(
            "MY-05 V41 워커 흉내: 버전 1로 읽은 뒤 고침(버전 2), 버전 1 조건으로 임베딩 쓰기 → 0행, 임베딩 없음. 대조: 버전 2 조건 → 1행 / 지운 문장에 지금 버전 조건으로 쓰기 → 0행, 임베딩 없음. 대조: 안 지운 문장 → 1행")
    void workerWritesOnlyCurrentVersion() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "늦은 임베딩 책"), Page.of("늦게 임베딩될 문장", "지울 문장", "남길 문장"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String edited = rows.confirmed(c.sessionId(), "늦게 임베딩될 문장");
        long editedInternal = rows.internalId(edited);
        String vector = My05EditRows.unitVector();

        // 워커가 버전 1을 읽었다
        int read = edits.textVersion(editedInternal);
        assertThat(read).isEqualTo(1);
        // 그 사이 사용자가 고친다
        expectJson(edit(user, edited, "그 사이 고친 글", "manual"), 200);
        assertThat(edits.textVersion(editedInternal)).isEqualTo(2);

        assertThat(edits.workerWritesEmbedding(editedInternal, read, vector)).isZero();
        assertThat(edits.hasEmbedding(editedInternal)).isFalse();
        // 대조: 새 작업이 읽은 버전 2로는 쓴다
        assertThat(edits.workerWritesEmbedding(editedInternal, 2, vector)).isEqualTo(1);
        assertThat(edits.hasEmbedding(editedInternal)).isTrue();

        long deleted = rows.internalId(rows.confirmed(c.sessionId(), "지울 문장"));
        long kept = rows.internalId(rows.confirmed(c.sessionId(), "남길 문장"));
        // DELETE API는 뒤 단위에서 생긴다
        rows.markDeleted(rows.confirmed(c.sessionId(), "지울 문장"), clock().now());

        assertThat(edits.workerWritesEmbedding(deleted, edits.textVersion(deleted), vector))
                .isZero();
        assertThat(edits.hasEmbedding(deleted)).isFalse();
        // 대조: 안 지운 문장은 지금 버전으로 쓴다
        assertThat(edits.workerWritesEmbedding(kept, edits.textVersion(kept), vector))
                .isEqualTo(1);
        assertThat(edits.hasEmbedding(kept)).isTrue();
    }
}
