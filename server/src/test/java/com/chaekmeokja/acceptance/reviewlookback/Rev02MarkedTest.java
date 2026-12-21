package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.WorkerResults.text;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import com.chaekmeokja.acceptance.support.WorkerResults.Sentence;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-02·03 표시한 문장은 같은 사진의 {@code mark_group}대로, 그 안에서 {@code idx}가 이어지는 구간마다 묶여 나온다
 * (P-REV-01). 문장 글은 {@code raw_text}를 공백 하나로 잇는다.
 * <p>
 * 워커 결과는 {@link WorkerResults}가 워커처럼 DB에 쓴다.
 */
class Rev02MarkedTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-02 V3 표준 사진 → marked가 [1~2 highlighter], [6~6 underline], 글은 1·2번 원문을 공백으로 이음")
    void standardPhotoMarkedGroups() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).standardPhoto(photoId);

        JsonNode marked = ReviewRequests.photo(ReviewRequests.review(user, sessionId), photoId)
                .get("marked");

        assertThat(marked).hasSize(2);
        assertThat(marked.get(0).get("start").asInt()).isEqualTo(1);
        assertThat(marked.get(0).get("end").asInt()).isEqualTo(2);
        assertThat(marked.get(0).get("markType").asString()).isEqualTo("highlighter");
        assertThat(marked.get(0).get("text").asString()).isEqualTo("페이지의 1번 문장입니다. 페이지의 2번 문장입니다.");
        assertThat(marked.get(1).get("start").asInt()).isEqualTo(6);
        assertThat(marked.get(1).get("end").asInt()).isEqualTo(6);
        assertThat(marked.get(1).get("markType").asString()).isEqualTo("underline");
        assertThat(marked.get(1).get("text").asString()).isEqualTo("페이지의 6번 문장입니다.");
    }

    @Test
    @DisplayName("REV-02 P-REV-01 V4 mark_group이 같은데 idx 3·4·6 → 묶음 [3~4], [6~6]")
    void gapInSameGroupSplitsIntoTwo() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        List<Sentence> sentences = new ArrayList<>();
        for (int idx = 0; idx < 8; idx++) {
            sentences.add(Sentence.plain(idx));
        }
        sentences.set(3, Sentence.plain(3).marked("highlighter", 7, "opencv"));
        sentences.set(4, Sentence.plain(4).marked("highlighter", 7, "opencv"));
        sentences.set(6, Sentence.plain(6).marked("highlighter", 7, "opencv"));
        new WorkerResults(dataSource).finish(photoId, "ready", sentences);

        JsonNode marked = ReviewRequests.photo(ReviewRequests.review(user, sessionId), photoId)
                .get("marked");

        assertThat(marked).hasSize(2);
        assertThat(marked.get(0).get("start").asInt()).isEqualTo(3);
        assertThat(marked.get(0).get("end").asInt()).isEqualTo(4);
        assertThat(marked.get(0).get("markType").asString()).isEqualTo("highlighter");
        assertThat(marked.get(0).get("text").asString()).isEqualTo(text(3) + " " + text(4));
        assertThat(marked.get(1).get("start").asInt()).isEqualTo(6);
        assertThat(marked.get(1).get("end").asInt()).isEqualTo(6);
        assertThat(marked.get(1).get("markType").asString()).isEqualTo("highlighter");
        assertThat(marked.get(1).get("text").asString()).isEqualTo(text(6));
    }
}
