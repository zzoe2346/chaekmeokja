package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.My05EditRequests.edit;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * LIB-05 책을 지우면 그 책 문장의 임베딩 작업도 함께 사라진다({@code processing_jobs.highlight_id}의 {@code ON DELETE CASCADE}). 작업은 고치기 API로 만든다.
 */
class My05EditBookDeleteTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("LIB-05 V60 A책을 지움 → A책 문장과 그 임베딩 작업이 사라지고, B책 문장과 작업은 남는다")
    void deleteBookRemovesItsEmbedJobs() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        String bookA = MySentenceSetup.addBook(user, "지울 A책");
        String bookB = MySentenceSetup.addBook(user, "남길 B책");
        Completed a = MySentenceSetup.complete(user, worker, bookA, Page.of("A책 문장"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(a.sessionId());
        Completed b = MySentenceSetup.complete(user, worker, bookB, Page.of("B책 문장"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(b.sessionId());
        String aId = rows.confirmed(a.sessionId(), "A책 문장");
        String bId = rows.confirmed(b.sessionId(), "B책 문장");
        long aInternal = rows.internalId(aId);
        long bInternal = rows.internalId(bId);

        expectJson(edit(user, aId, "고친 A책 문장", "manual"), 200);
        expectJson(edit(user, bId, "고친 B책 문장", "manual"), 200);
        List<Map<String, Object>> aJobs = edits.embedJobRows(aInternal);
        List<Map<String, Object>> bJobs = edits.embedJobRows(bInternal);
        assertThat(aJobs).hasSize(1);
        assertThat(bJobs).hasSize(1);
        long aJob = ((Number) aJobs.get(0).get("id")).longValue();
        long bJob = ((Number) bJobs.get(0).get("id")).longValue();

        user.api()
                .delete()
                .uri("/books/{bookId}", bookA)
                .exchange()
                .expectStatus()
                .isNoContent();

        assertThat(edits.highlightExists(aInternal)).isFalse();
        assertThat(edits.jobExists(aJob)).isFalse();

        assertThat(edits.highlightExists(bInternal)).isTrue();
        assertThat(edits.jobExists(bJob)).isTrue();
        assertThat(edits.queuedEmbedJobs(bInternal)).isEqualTo(1);
        assertThat(edits.editedText(bInternal)).isEqualTo("고친 B책 문장");
    }
}
