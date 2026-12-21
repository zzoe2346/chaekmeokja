package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.itemTexts;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.list;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.search;
import static com.chaekmeokja.acceptance.highlightmysentences.My05EditRequests.body;
import static com.chaekmeokja.acceptance.highlightmysentences.My05EditRequests.edit;
import static com.chaekmeokja.acceptance.highlightmysentences.My05EditRequests.patch;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-05 문장을 직접 고친다: 원문은 남고 방법이 기록되며, 보이는 글이 바뀌면 {@code text_version}이 오르고 임베딩 작업이 등록된다.
 */
class My05EditTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-05 V31 {editedText, editMethod: \"manual\"} → 200 상세 모양, edited_text 저장, edit_method = manual, 원문 text 그대로, text_version 1→2, embed_highlight queued 1개")
    void manualEditSavesAndQueuesEmbedding() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "고쳐 볼 책");
        Completed c = MySentenceSetup.complete(
                user, worker, bookId, Page.of("글짜가 틀린 문장").highlighted());
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String id = rows.confirmed(c.sessionId(), "글짜가 틀린 문장");
        long internal = rows.internalId(id);
        assertThat(edits.textVersion(internal)).isEqualTo(1);
        assertThat(edits.embedJobs(internal)).isZero();

        Instant editedAt = clock().now();
        JsonNode detail = expectJson(edit(user, id, "글자가 맞는 문장", "manual"), 200);

        assertThat(detail.get("id").asString()).isEqualTo(id);
        assertThat(detail.get("text").asString()).isEqualTo("글자가 맞는 문장");
        assertThat(detail.get("originalText").asString()).isEqualTo("글짜가 틀린 문장");
        assertThat(detail.get("editMethod").asString()).isEqualTo("manual");
        assertThat(detail.get("sentenceCount").asInt()).isEqualTo(1);
        assertThat(detail.get("book").get("id").asString()).isEqualTo(bookId);
        assertThat(detail.get("book").get("title").asString()).isEqualTo("고쳐 볼 책");
        assertThat(detail.get("page").asInt()).isEqualTo(158);
        assertThat(detail.get("markType").asString()).isEqualTo("highlighter");
        assertThat(detail.get("savedAt").asString()).isNotBlank();
        assertThat(detail.get("photoId").asString()).isEqualTo(c.photoId());
        assertThat(detail.get("actions")).isEmpty();

        assertThat(edits.editedText(internal)).isEqualTo("글자가 맞는 문장");
        assertThat(edits.editMethod(internal)).isEqualTo("manual");
        assertThat(edits.originalText(internal)).isEqualTo("글짜가 틀린 문장");
        assertThat(edits.textVersion(internal)).isEqualTo(2);

        List<Map<String, Object>> jobs = edits.embedJobRows(internal);
        assertThat(jobs).hasSize(1);
        Map<String, Object> job = jobs.get(0);
        assertThat(job.get("status")).isEqualTo("queued");
        assertThat(job.get("image_id")).isNull();
        assertThat(((Number) job.get("attempts")).intValue()).isZero();
        assertThat(((Timestamp) job.get("run_after")).toInstant()).isEqualTo(editedAt);
    }

    @Test
    @DisplayName("MY-05 V32 editMethod: \"ai\" → edit_method = ai")
    void aiEditRecordsMethod() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "AI로 고친 책"), Page.of("인공지능이 고칠 문장", "직접 고칠 문장"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String ai = rows.confirmed(c.sessionId(), "인공지능이 고칠 문장");
        String manual = rows.confirmed(c.sessionId(), "직접 고칠 문장");

        JsonNode detail = expectJson(edit(user, ai, "인공지능이 고친 문장", "ai"), 200);
        assertThat(detail.get("editMethod").asString()).isEqualTo("ai");
        assertThat(edits.editMethod(rows.internalId(ai))).isEqualTo("ai");
        assertThat(edits.editedText(rows.internalId(ai))).isEqualTo("인공지능이 고친 문장");

        // 대조: manual로 보내면 manual
        expectJson(edit(user, manual, "직접 고친 문장", "manual"), 200);
        assertThat(edits.editMethod(rows.internalId(manual))).isEqualTo("manual");
    }

    @Test
    @DisplayName("MY-05 V33 고친 문장에 editedText: null → edited_text·edit_method null, text_version +1, 작업 등록")
    void nullRevertsToOriginal() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(user, worker, MySentenceSetup.addBook(user, "되돌릴 책"), Page.of("되돌릴 원문"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String id = rows.confirmed(c.sessionId(), "되돌릴 원문");
        long internal = rows.internalId(id);
        // 고친 상태: API로 고친 뒤 그 작업은 워커가 마친 것으로 둔다(되돌리기가 새 작업을 넣는지 보려고)
        expectJson(edit(user, id, "고쳐 둔 글", "manual"), 200);
        edits.finishEmbedJobs(internal);
        int before = edits.textVersion(internal);
        assertThat(edits.queuedEmbedJobs(internal)).isZero();

        JsonNode detail = expectJson(edit(user, id, null, "manual"), 200);

        assertThat(detail.get("text").asString()).isEqualTo("되돌릴 원문");
        assertThat(detail.get("editMethod").isNull()).isTrue();
        assertThat(edits.editedText(internal)).isNull();
        assertThat(edits.editMethod(internal)).isNull();
        assertThat(edits.originalText(internal)).isEqualTo("되돌릴 원문");
        assertThat(edits.textVersion(internal)).isEqualTo(before + 1);
        assertThat(edits.queuedEmbedJobs(internal)).isEqualTo(1);
    }

    @Test
    @DisplayName("MY-05 V34 원문과 같은 글 → edited_text null(되돌리기와 같음)")
    void sameAsOriginalIsRevert() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "원문 그대로인 책"), Page.of("고치지 않은 원문", "고쳤다 돌아올 원문"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String untouched = rows.confirmed(c.sessionId(), "고치지 않은 원문");
        String edited = rows.confirmed(c.sessionId(), "고쳤다 돌아올 원문");
        expectJson(edit(user, edited, "잠시 고친 글", "manual"), 200);
        assertThat(edits.editedText(rows.internalId(edited))).isEqualTo("잠시 고친 글");

        // 고치지 않은 문장에 원문 그대로
        JsonNode first = expectJson(edit(user, untouched, "고치지 않은 원문", "manual"), 200);
        assertThat(first.get("text").asString()).isEqualTo("고치지 않은 원문");
        assertThat(first.get("editMethod").isNull()).isTrue();
        assertThat(edits.editedText(rows.internalId(untouched))).isNull();
        assertThat(edits.editMethod(rows.internalId(untouched))).isNull();

        // 고친 문장에 원문 그대로
        JsonNode second = expectJson(edit(user, edited, "고쳤다 돌아올 원문", "ai"), 200);
        assertThat(second.get("text").asString()).isEqualTo("고쳤다 돌아올 원문");
        assertThat(second.get("editMethod").isNull()).isTrue();
        assertThat(edits.editedText(rows.internalId(edited))).isNull();
        assertThat(edits.editMethod(rows.internalId(edited))).isNull();
    }

    @Test
    @DisplayName(
            "MY-05 V35 manual로 고친 문장에 같은 글을 editMethod: \"ai\"로 보냄 → 200, edit_method = ai, text_version 그대로, 새 작업 없음")
    void sameTextOnlyChangesMethod() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "같은 글 책"), Page.of("같은 글로 다시 보낼 원문"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String id = rows.confirmed(c.sessionId(), "같은 글로 다시 보낼 원문");
        long internal = rows.internalId(id);
        expectJson(edit(user, id, "한 번 고친 글", "manual"), 200);
        // 첫 고침의 작업은 워커가 마친 것으로: 두 번째 PATCH가 새 작업을 넣으면 queued가 다시 생긴다
        edits.finishEmbedJobs(internal);
        int version = edits.textVersion(internal);
        assertThat(edits.embedJobs(internal)).isEqualTo(1);

        JsonNode detail = expectJson(edit(user, id, "한 번 고친 글", "ai"), 200);

        assertThat(detail.get("editMethod").asString()).isEqualTo("ai");
        assertThat(edits.editMethod(internal)).isEqualTo("ai");
        assertThat(edits.editedText(internal)).isEqualTo("한 번 고친 글");
        assertThat(edits.textVersion(internal)).isEqualTo(version);
        assertThat(edits.queuedEmbedJobs(internal)).isZero();
        assertThat(edits.embedJobs(internal)).isEqualTo(1);
    }

    @Test
    @DisplayName(
            "MY-05 V36 editedText 빈 문자열·공백만·2001자, 키 없음, editMethod 없음, editMethod: \"auto\" → 모두 422 VALIDATION_FAILED, 글 그대로 / 1000자 → 200 / \"  글  \" → 200, edited_text = \"글\" / 앞뒤 공백을 붙인 1000자 → 200")
    void validatesBody() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(user, worker, MySentenceSetup.addBook(user, "검사할 책"), Page.of("검사할 원문"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String id = rows.confirmed(c.sessionId(), "검사할 원문");
        long internal = rows.internalId(id);

        Map<String, Object> noEditedText = new LinkedHashMap<>();
        noEditedText.put("editMethod", "manual");
        Map<String, Object> noEditMethod = new LinkedHashMap<>();
        noEditMethod.put("editedText", "방법 없는 글");
        List<Map<String, Object>> invalid = List.of(
                body("", "manual"),
                body("   ", "manual"),
                body("가".repeat(2001), "manual"),
                noEditedText,
                noEditMethod,
                body("방법이 틀린 글", "auto"));
        for (Map<String, Object> bad : invalid) {
            expectError(patch(user, id, bad), 422, "VALIDATION_FAILED");
        }
        assertThat(edits.editedText(internal)).isNull();
        assertThat(edits.editMethod(internal)).isNull();
        assertThat(edits.originalText(internal)).isEqualTo("검사할 원문");
        assertThat(edits.textVersion(internal)).isEqualTo(1);
        assertThat(edits.embedJobs(internal)).isZero();

        String max = "나".repeat(1000);
        expectJson(edit(user, id, max, "manual"), 200);
        assertThat(edits.editedText(internal)).isEqualTo(max);

        JsonNode trimmed = expectJson(edit(user, id, "  글  ", "manual"), 200);
        assertThat(trimmed.get("text").asString()).isEqualTo("글");
        assertThat(edits.editedText(internal)).isEqualTo("글");

        String paddedMax = "다".repeat(1000);
        expectJson(edit(user, id, "  " + paddedMax + "  ", "manual"), 200);
        assertThat(edits.editedText(internal)).isEqualTo(paddedMax);
    }

    @Test
    @DisplayName("MY-05 V39 남의 문장 PATCH → 404, 그 문장 글 그대로 / 지운 문장·dismissed 문장 PATCH → 404")
    void hiddenHighlightsAreNotFound() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My05EditRows edits = new My05EditRows(dataSource);
        TestUser owner = signUp();
        TestUser stranger = signUp();
        Completed c = MySentenceSetup.complete(
                owner,
                worker,
                MySentenceSetup.addBook(owner, "주인 있는 책"),
                Page.of("주인의 문장", "지운 문장", "내가 고칠 문장").withDismissed("고르지 않은 문장"));
        // 준비: 되짚어 보기 완료가 넣은 임베딩 작업을 치워 "작업 없음"에서 시작한다
        edits.clearReviewEmbedJobs(c.sessionId());
        String owned = rows.confirmed(c.sessionId(), "주인의 문장");
        String deleted = rows.confirmed(c.sessionId(), "지운 문장");
        String mine = rows.confirmed(c.sessionId(), "내가 고칠 문장");
        String dismissed = rows.id(c.sessionId(), "dismissed", "고르지 않은 문장");
        // DELETE API는 뒤 단위에서 생긴다
        rows.markDeleted(deleted, clock().now());

        expectError(edit(stranger, owned, "남이 고친 글", "manual"), 404, "NOT_FOUND");
        long ownedInternal = rows.internalId(owned);
        assertThat(edits.editedText(ownedInternal)).isNull();
        assertThat(edits.editMethod(ownedInternal)).isNull();
        assertThat(edits.textVersion(ownedInternal)).isEqualTo(1);
        assertThat(edits.embedJobs(ownedInternal)).isZero();

        expectError(edit(owner, deleted, "지운 뒤 고친 글", "manual"), 404, "NOT_FOUND");
        expectError(edit(owner, dismissed, "고르지 않은 것을 고친 글", "manual"), 404, "NOT_FOUND");
        assertThat(edits.editedText(rows.internalId(deleted))).isNull();
        assertThat(edits.editedText(rows.internalId(dismissed))).isNull();
        assertThat(edits.embedJobs(rows.internalId(deleted))).isZero();
        assertThat(edits.embedJobs(rows.internalId(dismissed))).isZero();

        // 대조: 주인은 자기 문장을 고친다
        expectJson(edit(owner, mine, "주인이 고친 글", "manual"), 200);
        assertThat(edits.editedText(rows.internalId(mine))).isEqualTo("주인이 고친 글");
    }

    @Test
    @DisplayName("MY-05 V40 고친 뒤 목록·검색이 고친 글로 보이고 찾아진다")
    void listAndSearchShowEditedText() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "검색할 책"), Page.of("오타가낀 옛글", "그대로 둔 문장"));
        String edited = rows.confirmed(c.sessionId(), "오타가낀 옛글");
        String untouched = rows.confirmed(c.sessionId(), "그대로 둔 문장");

        expectJson(edit(user, edited, "새로고친 낱말이 든 글", "manual"), 200);

        Map<String, String> textById = new HashMap<>();
        expectJson(list(user), 200)
                .get("items")
                .forEach(item ->
                        textById.put(item.get("id").asString(), item.get("text").asString()));
        assertThat(textById).containsOnlyKeys(edited, untouched);
        assertThat(textById.get(edited)).isEqualTo("새로고친 낱말이 든 글");
        assertThat(textById.get(untouched)).isEqualTo("그대로 둔 문장");

        assertThat(itemTexts(expectJson(search(user, "새로고친"), 200))).containsExactly("새로고친 낱말이 든 글");
        // 대조: 원문에만 있던 낱말로는 못 찾는다
        assertThat(itemTexts(expectJson(search(user, "오타가낀"), 200))).isEmpty();
    }
}
