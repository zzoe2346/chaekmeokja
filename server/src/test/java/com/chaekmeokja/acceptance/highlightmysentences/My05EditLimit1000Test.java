package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.My05EditRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.My05EditRequests.edit;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-05 고친 문장의 글자 상한이 1000자다. 이미
 * 1000자가 넘게 저장된 문장은 그대로 읽히고, 고칠 때만 1000자 안이어야 저장된다.
 */
class My05EditLimit1000Test extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V28 editedText 1000자 → 200 / 1001자 → 422 VALIDATION_FAILED / 대조군: 2001자 → 422")
    void editLimitIs1000() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c =
                MySentenceSetup.complete(user, worker, MySentenceSetup.addBook(user, "상한을 볼 책"), Page.of("상한을 볼 원문"));
        String id = rows.confirmed(c.sessionId(), "상한을 볼 원문");
        long internal = rows.internalId(id);

        expectError(edit(user, id, "가".repeat(1001), "manual"), 422, "VALIDATION_FAILED");
        assertThat(edits.editedText(internal)).isNull();
        assertThat(edits.originalText(internal)).isEqualTo("상한을 볼 원문");

        expectError(edit(user, id, "나".repeat(2001), "manual"), 422, "VALIDATION_FAILED");
        assertThat(edits.editedText(internal)).isNull();

        String max = "다".repeat(1000);
        JsonNode saved = expectJson(edit(user, id, max, "manual"), 200);
        assertThat(saved.get("text").asString()).isEqualTo(max);
        assertThat(edits.editedText(internal)).isEqualTo(max);
    }

    @Test
    @DisplayName("MY-05 V30 1500자로 저장된 문장(DB에 직접) GET /highlights/{id} → 200, 본문 1500자 / 1500자로 고침 → 422, 문장 그대로")
    void longSavedSentenceStaysReadable() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "긴 문장이 있는 책"), Page.of("긴 문장의 원문"));
        String id = rows.confirmed(c.sessionId(), "긴 문장의 원문");
        long internal = rows.internalId(id);
        // 준비: 옛 상한(2000자) 때 고쳐 저장된 1500자 문장. 지금 상한에서는 API로 만들 수 없어 칸을 직접 쓴다
        String saved1500 = "라".repeat(1500);
        rows.markEdited(id, saved1500);

        JsonNode before = expectJson(detail(user, id), 200);
        assertThat(before.get("text").asString()).hasSize(1500);
        assertThat(before.get("text").asString()).isEqualTo(saved1500);

        expectError(edit(user, id, "마".repeat(1500), "manual"), 422, "VALIDATION_FAILED");
        assertThat(edits.editedText(internal)).isEqualTo(saved1500);
        assertThat(edits.originalText(internal)).isEqualTo("긴 문장의 원문");
        JsonNode after = expectJson(detail(user, id), 200);
        assertThat(after.get("text").asString()).isEqualTo(saved1500);
    }
}
