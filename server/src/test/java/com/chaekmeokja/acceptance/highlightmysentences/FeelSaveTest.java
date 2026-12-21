package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.body;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.put;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 문장 하나에 감상(울림 {@code rating}, 감정 {@code emotions}, 한 줄 감상 {@code memo}) 하나를 저장하고, 문장 상세에서 읽는다.
 * {@code PUT /highlights/{id}/feeling}의 응답은 {@code GET /highlights/{id}}와 같은 문장 상세다.
 */
class FeelSaveTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("FEEL V1 감상을 남기지 않은 문장 GET /highlights/{id} → 200, feeling 키가 있고 null")
    void detailWithoutFeelingHasNullFeeling() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "감상 없는 책"), Page.of("아직 감상을 남기지 않은 문장"));
        String id = rows.confirmed(c.sessionId(), "아직 감상을 남기지 않은 문장");

        JsonNode body = expectJson(detail(user, id), 200);

        assertThat(body.get("id").asString()).isEqualTo(id);
        assertThat(body.has("feeling")).isTrue();
        assertThat(body.get("feeling").isNull()).isTrue();
    }

    @Test
    @DisplayName(
            "FEEL V2 PUT /highlights/{id}/feeling {rating: 4, emotions: [comfort, insight], memo} → 200 문장 상세 모양, feeling = 보낸 값, updatedAt = 지금(UTC) / GET 상세의 feeling도 같음, 옆 문장은 feeling null")
    void savesFeelingAndShowsItInDetail() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "감상을 남길 책");
        Completed c = MySentenceSetup.complete(
                user, worker, bookId, Page.of("마음에 울린 문장", "감상을 남기지 않을 옆 문장").highlighted());
        String id = rows.confirmed(c.sessionId(), "마음에 울린 문장");
        String neighbor = rows.confirmed(c.sessionId(), "감상을 남기지 않을 옆 문장");

        Instant savedAt = clock().now();
        JsonNode body = expectJson(save(user, id, 4, List.of("comfort", "insight"), "오늘 하루를 버티게 한 문장"), 200);

        // 응답은 GET /highlights/{id}와 같은 문장 상세 모양이다
        assertThat(body.get("id").asString()).isEqualTo(id);
        assertThat(body.get("text").asString()).isEqualTo("마음에 울린 문장");
        assertThat(body.get("book").get("id").asString()).isEqualTo(bookId);
        assertThat(body.get("book").get("title").asString()).isEqualTo("감상을 남길 책");
        assertThat(body.get("page").asInt()).isEqualTo(158);
        assertThat(body.get("markType").asString()).isEqualTo("highlighter");
        assertThat(body.get("photoId").asString()).isEqualTo(c.photoId());
        assertThat(body.get("actions")).isEmpty();

        JsonNode feeling = body.get("feeling");
        assertThat(feeling.get("rating").asInt()).isEqualTo(4);
        assertThat(emotions(feeling)).containsExactly("comfort", "insight");
        assertThat(feeling.get("memo").asString()).isEqualTo("오늘 하루를 버티게 한 문장");
        assertThat(feeling.get("updatedAt").asString()).endsWith("Z");
        assertThat(Instant.parse(feeling.get("updatedAt").asString())).isEqualTo(savedAt);

        JsonNode read = expectJson(detail(user, id), 200).get("feeling");
        assertThat(read.get("rating").asInt()).isEqualTo(4);
        assertThat(emotions(read)).containsExactly("comfort", "insight");
        assertThat(read.get("memo").asString()).isEqualTo("오늘 하루를 버티게 한 문장");
        assertThat(Instant.parse(read.get("updatedAt").asString())).isEqualTo(savedAt);
        assertThat(feelings.countOf(id)).isEqualTo(1);

        // 대조: 같은 사진의 옆 문장에는 감상이 붙지 않는다
        assertThat(expectJson(detail(user, neighbor), 200).get("feeling").isNull())
                .isTrue();
        assertThat(feelings.countOf(neighbor)).isZero();
    }

    @Test
    @DisplayName(
            "FEEL V3 같은 본문을 두 번 PUT → 둘 다 200, 같은 feeling, highlight_feelings 행 1개 / 5분 뒤 다른 본문 PUT → 덮어씀(감정은 합치지 않음), 행 1개, updatedAt = 그때")
    void samePutTwiceKeepsOneFeeling() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "두 번 보낼 책"), Page.of("두 번 감상을 보낼 문장"));
        String id = rows.confirmed(c.sessionId(), "두 번 감상을 보낼 문장");

        JsonNode first = expectJson(save(user, id, 5, List.of("awe", "empathy"), "두 번 보내도 하나"), 200)
                .get("feeling");
        JsonNode second = expectJson(save(user, id, 5, List.of("awe", "empathy"), "두 번 보내도 하나"), 200)
                .get("feeling");

        for (JsonNode feeling : List.of(first, second)) {
            assertThat(feeling.get("rating").asInt()).isEqualTo(5);
            assertThat(emotions(feeling)).containsExactly("awe", "empathy");
            assertThat(feeling.get("memo").asString()).isEqualTo("두 번 보내도 하나");
        }
        assertThat(feelings.countOf(id)).isEqualTo(1);

        clock().advance(Duration.ofMinutes(5));
        Instant changedAt = clock().now();
        JsonNode changed = expectJson(save(user, id, 2, List.of("question"), "다시 읽으니 생각이 바뀌었다"), 200)
                .get("feeling");

        assertThat(changed.get("rating").asInt()).isEqualTo(2);
        assertThat(emotions(changed)).containsExactly("question");
        assertThat(changed.get("memo").asString()).isEqualTo("다시 읽으니 생각이 바뀌었다");
        assertThat(Instant.parse(changed.get("updatedAt").asString())).isEqualTo(changedAt);
        JsonNode read = expectJson(detail(user, id), 200).get("feeling");
        assertThat(read.get("rating").asInt()).isEqualTo(2);
        assertThat(emotions(read)).containsExactly("question");
        assertThat(read.get("memo").asString()).isEqualTo("다시 읽으니 생각이 바뀌었다");
        assertThat(feelings.countOf(id)).isEqualTo(1);
    }

    @Test
    @DisplayName(
            "FEEL V4 감상 없는 문장에 같은 본문 PUT을 동시에 다섯 번 × 문장 5개 → 모두 200, 문장마다 highlight_feelings 행 1개, GET feeling = 보낸 값")
    void concurrentFirstPutsKeepOneRow() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        List<String> texts = List.of("겹쳐 보낼 첫 문장", "겹쳐 보낼 둘째 문장", "겹쳐 보낼 셋째 문장", "겹쳐 보낼 넷째 문장", "겹쳐 보낼 다섯째 문장");
        Completed c = MySentenceSetup.complete(user, worker, MySentenceSetup.addBook(user, "겹쳐 보낼 책"), Page.of(texts));

        for (String text : texts) {
            String id = rows.confirmed(c.sessionId(), text);

            List<ApiResponse> responses =
                    Concurrently.run(5, i -> ApiResponse.of(save(user, id, 3, List.of("resolve"), "동시에 보낸 감상")));

            assertThat(responses).extracting(ApiResponse::status).as(text).containsOnly(200);
            assertThat(feelings.countOf(id)).as(text).isEqualTo(1);
            JsonNode read = expectJson(detail(user, id), 200).get("feeling");
            assertThat(read.get("rating").asInt()).as(text).isEqualTo(3);
            assertThat(emotions(read)).as(text).containsExactly("resolve");
            assertThat(read.get("memo").asString()).as(text).isEqualTo("동시에 보낸 감상");
        }
    }

    @Test
    @DisplayName(
            "FEEL V5 본문에서 빠진 칸·null 칸 → 빈 값: {rating: 3} → emotions [], memo \"\" / {emotions: [resolve]} → rating null, memo \"\" / {memo} → rating null, emotions [] / {rating: 2, emotions: null, memo: null} → emotions [], memo \"\"")
    void missingFieldsAreEmpty() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user,
                worker,
                MySentenceSetup.addBook(user, "칸을 비울 책"),
                Page.of("울림만 남길 문장", "감정만 남길 문장", "감상만 남길 문장", "null을 보낼 문장"));
        String ratingOnly = rows.confirmed(c.sessionId(), "울림만 남길 문장");
        String emotionsOnly = rows.confirmed(c.sessionId(), "감정만 남길 문장");
        String memoOnly = rows.confirmed(c.sessionId(), "감상만 남길 문장");
        String nulls = rows.confirmed(c.sessionId(), "null을 보낼 문장");

        Map<String, Object> rating = new LinkedHashMap<>();
        rating.put("rating", 3);
        JsonNode a = expectJson(put(user, ratingOnly, rating), 200).get("feeling");
        assertThat(a.get("rating").asInt()).isEqualTo(3);
        assertThat(a.get("emotions").isArray()).isTrue();
        assertThat(a.get("emotions")).isEmpty();
        assertThat(a.get("memo").asString()).isEqualTo("");

        Map<String, Object> emotionList = new LinkedHashMap<>();
        emotionList.put("emotions", List.of("resolve"));
        JsonNode b = expectJson(put(user, emotionsOnly, emotionList), 200).get("feeling");
        assertThat(b.has("rating")).isTrue();
        assertThat(b.get("rating").isNull()).isTrue();
        assertThat(emotions(b)).containsExactly("resolve");
        assertThat(b.get("memo").asString()).isEqualTo("");

        Map<String, Object> memo = new LinkedHashMap<>();
        memo.put("memo", "한 줄만 남긴다");
        JsonNode m = expectJson(put(user, memoOnly, memo), 200).get("feeling");
        assertThat(m.has("rating")).isTrue();
        assertThat(m.get("rating").isNull()).isTrue();
        assertThat(m.get("emotions").isArray()).isTrue();
        assertThat(m.get("emotions")).isEmpty();
        assertThat(m.get("memo").asString()).isEqualTo("한 줄만 남긴다");

        JsonNode n = expectJson(put(user, nulls, body(2, null, null)), 200).get("feeling");
        assertThat(n.get("rating").asInt()).isEqualTo(2);
        assertThat(n.get("emotions").isArray()).isTrue();
        assertThat(n.get("emotions")).isEmpty();
        assertThat(n.get("memo").asString()).isEqualTo("");

        // GET도 같은 빈 값 모양
        JsonNode read = expectJson(detail(user, emotionsOnly), 200).get("feeling");
        assertThat(read.get("rating").isNull()).isTrue();
        assertThat(emotions(read)).containsExactly("resolve");
        assertThat(read.get("memo").asString()).isEqualTo("");
    }
}
