package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * REV-08 다시 찍으면 이전 사진의 결과가 남지 않는다: 다시 찍기 등록 때 이전 사진의 {@code page_sentences}·{@code review_drafts}가
 * 지워진다. {@code replaced} 사진은 조회에 나오지 않아 DB로 본다.
 */
class Rev08RetakeClearsDraftTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-08 V42 ready 사진에 draft 저장 뒤 다시 찍기 → 이전 사진의 page_sentences·review_drafts 행 없음, 다른 사진의 행은 그대로")
    void retakeRemovesOldResults() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        DraftRows rows = new DraftRows(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String oldId = ReviewSetup.registerPhoto(user, sessionId, 1);
        String keptId = ReviewSetup.registerPhoto(user, sessionId, 2);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(oldId);
        worker.standardPhoto(keptId);
        expectJson(DraftRequests.put(user, sessionId, oldId, DraftRequests.selections(range(1, 2))), 200);
        expectJson(DraftRequests.put(user, sessionId, keptId, DraftRequests.selections(range(6, 6))), 200);
        assertThat(rows.sentenceCount(oldId)).isEqualTo(10);
        assertThat(rows.draftCount(oldId)).isEqualTo(1);

        ReviewSetup.retakePhoto(user, sessionId, oldId);

        assertThat(rows.sentenceCount(oldId)).isZero();
        assertThat(rows.draftCount(oldId)).isZero();
        assertThat(rows.sentenceCount(keptId)).isEqualTo(10);
        assertThat(rows.draftCount(keptId)).isEqualTo(1);
    }
}
