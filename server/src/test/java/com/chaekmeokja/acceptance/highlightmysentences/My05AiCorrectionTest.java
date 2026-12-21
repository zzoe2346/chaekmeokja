package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-05 AI로 고치기는 저장하지 않고 결과만 준다. 결과가 지금 글과 같거나 너무 많이 바뀌면 버린다(P-MY-04).
 */
class My05AiCorrectionTest extends TextCorrectorTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-05 V46 교정기가 고친 글을 줌 → 200 changed: true, suggestedText, promptVersion: \"fix-v1\", DB 글·text_version 그대로")
    void suggestsWithoutSaving() {
        TestUser user = signUp();
        String original = "질문은 답보다 오래 남늗다.";
        String fixed = "질문은 답보다 오래 남는다.";
        String id = sentence(user, "고쳐 볼 책", original);
        My05AiRows rows = new My05AiRows(dataSource);
        Map<String, Object> before = rows.highlight(id);
        corrector().answer(fixed);

        JsonNode body = expectJson(My05AiRequests.correct(user, id), 200);

        assertThat(body.get("changed").asBoolean()).isTrue();
        assertThat(body.get("suggestedText").asString()).isEqualTo(fixed);
        assertThat(body.get("promptVersion").asString()).isEqualTo("fix-v1");
        assertThat(corrector().calls()).isEqualTo(1);
        assertThat(corrector().lastRequest().target()).isEqualTo(original);

        Map<String, Object> after = rows.highlight(id);
        assertThat(after.get("text")).isEqualTo(original);
        assertThat(after.get("edited_text")).isNull();
        assertThat(after.get("edit_method")).isNull();
        assertThat(((Number) after.get("text_version")).intValue()).isEqualTo(1);
        assertThat(after).isEqualTo(before);
    }

    @Test
    @DisplayName("MY-05 V47 교정기가 지금 글과 같은 글을 줌 → changed: false, suggestedText = 지금 글")
    void sameTextIsNotChanged() {
        TestUser user = signUp();
        String text = "오늘 읽은 문장은 오늘의 나를 만든다.";
        String id = sentence(user, "그대로 둘 책", text);
        corrector().echo();

        JsonNode body = expectJson(My05AiRequests.correct(user, id), 200);

        assertThat(body.get("changed").asBoolean()).isFalse();
        assertThat(body.get("suggestedText").asString()).isEqualTo(text);
        assertThat(corrector().calls()).isEqualTo(1);
    }

    @Test
    @DisplayName("MY-05 P-MY-04 V48 20자 문장에 30자 결과 → changed: false, suggestedText = 지금 글 / 대조: 23자 결과 → changed: true")
    void tooMuchChangeIsDiscarded() {
        TestUser user = signUp();
        String text = "오래 읽은 책은 손때가 묻어 있엇다.";
        String thirty = "오래 읽은 책은 손때가 묻어 있었다. 그리고 또 다른책";
        String twentyThree = "오래 읽은 책은 손때가 묻어 있었다 한다.";
        assertThat(text).hasSize(20);
        assertThat(thirty).hasSize(30);
        assertThat(twentyThree).hasSize(23);
        String id = sentence(user, "많이 바뀌는 책", text);
        corrector().answerNext(thirty);
        corrector().answerNext(twentyThree);

        JsonNode discarded = expectJson(My05AiRequests.correct(user, id), 200);
        assertThat(discarded.get("changed").asBoolean()).isFalse();
        assertThat(discarded.get("suggestedText").asString()).isEqualTo(text);

        JsonNode kept = expectJson(My05AiRequests.correct(user, id), 200);
        assertThat(kept.get("changed").asBoolean()).isTrue();
        assertThat(kept.get("suggestedText").asString()).isEqualTo(twentyThree);
        assertThat(corrector().calls()).isEqualTo(2);
    }

    private String sentence(TestUser user, String bookTitle, String text) {
        String bookId = MySentenceSetup.addBook(user, bookTitle);
        Completed c = MySentenceSetup.complete(user, new WorkerResults(dataSource), bookId, Page.of(text));
        return new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
    }
}
