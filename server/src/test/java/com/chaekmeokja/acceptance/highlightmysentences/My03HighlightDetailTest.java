package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.My03HighlightDetailRequests.detail;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Instant;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-03 문장 하나를 자세히 본다: 문장 전체, 원문, 고친 방법, 원본 사진 ID, 책·쪽수, 남긴 날짜, 그리고 대상 문장 밖은 404.
 */
class My03HighlightDetailTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-03 V15 고치지 않은 문장 → originalText = 원문, editMethod: null, photoId(ph_), actions [](2.2.0 앱 호환)")
    void detailOfUneditedSentence() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "자세히 보는 책");
        Instant savedAt = clock().now();
        Completed c = MySentenceSetup.complete(
                user, worker, bookId, Page.of("고치지 않은 그대로의 문장").highlighted());
        String id = rows.confirmed(c.sessionId(), "고치지 않은 그대로의 문장");

        JsonNode body = expectJson(detail(user, id), 200);
        assertThat(body.get("id").asString()).isEqualTo(id);
        assertThat(body.get("text").asString()).isEqualTo("고치지 않은 그대로의 문장");
        assertThat(body.get("originalText").asString()).isEqualTo("고치지 않은 그대로의 문장");
        assertThat(body.has("editMethod")).isTrue();
        assertThat(body.get("editMethod").isNull()).isTrue();
        assertThat(body.get("photoId").asString()).startsWith("ph_").isEqualTo(c.photoId());
        assertThat(body.get("actions")).isEmpty();

        // 목록 항목 모양도 함께 준다
        assertThat(body.get("sentenceCount").asInt()).isEqualTo(1);
        assertThat(body.get("book").get("id").asString()).isEqualTo(bookId);
        assertThat(body.get("book").get("title").asString()).isEqualTo("자세히 보는 책");
        assertThat(body.get("page").asInt()).isEqualTo(158);
        assertThat(body.get("markType").asString()).isEqualTo("highlighter");
        assertThat(Instant.parse(body.get("savedAt").asString())).isEqualTo(savedAt);
    }

    @Test
    @DisplayName("MY-03 V16 직접 고친 문장 → text = 고친 글, originalText = 원문, editMethod: \"manual\"")
    void detailOfManuallyEditedSentence() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "고쳐 본 책");
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of("글짜가 틀린 원문", "손대지 않은 문장"));
        String edited = rows.confirmed(c.sessionId(), "글짜가 틀린 원문");
        String untouched = rows.confirmed(c.sessionId(), "손대지 않은 문장");
        rows.markEdited(edited, "글자가 맞는 고친 글");

        JsonNode body = expectJson(detail(user, edited), 200);
        assertThat(body.get("text").asString()).isEqualTo("글자가 맞는 고친 글");
        assertThat(body.get("originalText").asString()).isEqualTo("글짜가 틀린 원문");
        assertThat(body.get("editMethod").asString()).isEqualTo("manual");

        // 대조: 고치지 않은 옆 문장은 원문 그대로, editMethod null
        JsonNode other = expectJson(detail(user, untouched), 200);
        assertThat(other.get("text").asString()).isEqualTo("손대지 않은 문장");
        assertThat(other.get("originalText").asString()).isEqualTo("손대지 않은 문장");
        assertThat(other.get("editMethod").isNull()).isTrue();
    }

    @Test
    @DisplayName("MY-03 V17 직접 입력 문장 → markType: \"manual\", originalText: null")
    void detailOfManualInput() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "직접 적은 책");
        Completed c = MySentenceSetup.complete(
                user, worker, bookId, Page.of("사진에서 고른 문장").withManual("손으로 직접 적은 문장"));
        String manual = rows.confirmed(c.sessionId(), "손으로 직접 적은 문장");
        String picked = rows.confirmed(c.sessionId(), "사진에서 고른 문장");

        JsonNode body = expectJson(detail(user, manual), 200);
        assertThat(body.get("markType").asString()).isEqualTo("manual");
        assertThat(body.get("text").asString()).isEqualTo("손으로 직접 적은 문장");
        assertThat(body.has("originalText")).isTrue();
        assertThat(body.get("originalText").isNull()).isTrue();

        // 대조: 사진에서 고른 문장은 manual이 아니고 원문이 있다
        JsonNode other = expectJson(detail(user, picked), 200);
        assertThat(other.get("markType").asString()).isNotEqualTo("manual");
        assertThat(other.get("originalText").asString()).isEqualTo("사진에서 고른 문장");
    }

    @Test
    @DisplayName("MY-03 V19 남의 문장 → 404 / 지운 문장 → 404 / dismissed → 404 / 없는 ID → 404. 대조: 내 문장 → 200")
    void hidesOutsideTargetSentences() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser me = signUp();
        TestUser other = signUp();
        Completed mine = MySentenceSetup.complete(
                me,
                worker,
                MySentenceSetup.addBook(me, "내 상세 책"),
                Page.of("내가 남긴 문장", "지울 내 문장").withDismissed("고르지 않은 표시 문장"));
        Completed others =
                MySentenceSetup.complete(other, worker, MySentenceSetup.addBook(other, "남의 상세 책"), Page.of("남이 남긴 문장"));
        String myId = rows.confirmed(mine.sessionId(), "내가 남긴 문장");
        String deletedId = rows.confirmed(mine.sessionId(), "지울 내 문장");
        String dismissedId = rows.id(mine.sessionId(), "dismissed", "고르지 않은 표시 문장");
        String othersId = rows.confirmed(others.sessionId(), "남이 남긴 문장");

        // 대조: 지우기 전에는 내 문장 둘 다 보인다
        assertThat(expectJson(detail(me, deletedId), 200).get("text").asString())
                .isEqualTo("지울 내 문장");
        rows.markDeleted(deletedId, clock().now());

        expectError(detail(me, othersId), 404, "NOT_FOUND");
        expectError(detail(me, deletedId), 404, "NOT_FOUND");
        expectError(detail(me, dismissedId), 404, "NOT_FOUND");
        expectError(detail(me, "hl_doesnotexist0000"), 404, "NOT_FOUND");

        // 대조: 내 문장은 200, 남의 문장은 그 주인에게 200
        assertThat(expectJson(detail(me, myId), 200).get("id").asString()).isEqualTo(myId);
        assertThat(expectJson(detail(other, othersId), 200).get("text").asString())
                .isEqualTo("남이 남긴 문장");
    }
}
