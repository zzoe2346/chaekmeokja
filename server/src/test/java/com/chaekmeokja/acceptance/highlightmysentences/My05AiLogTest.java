package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.My05AiSetup.Done;
import com.chaekmeokja.acceptance.highlightmysentences.My05AiSetup.Range;
import com.chaekmeokja.acceptance.support.LogCapture;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 고치기·AI로 고치기의 로그에 글이 없다(로그와 이벤트에 문장 본문을 남기지 않는다,
 * [위험: 데이터노출]). 로그는 HTTP로 볼 수 없어 {@link LogCapture}로 서버 로그를 모은다. 성공한 교정과 실패한 교정(예외 로그)을
 * 모두 지나게 한다.
 */
class My05AiLogTest extends TextCorrectorTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V57 고치기·AI로 고치기 중 남은 로그에 문장 글·교정 결과 글이 없다")
    void noTextInLogs() {
        TestUser user = signUp();
        List<String> page = List.of(
                "앞의 앞 맥락으로 가는 문장이다.",
                "바로 앞 맥락으로 가는 문장이다.",
                "로그에 남으면 안 되는 원문이댜.",
                "바로 뒤 맥락으로 가는 문장이다.",
                "뒤의 뒤 맥락으로 가는 문장이다.");
        String original = page.get(2);
        String edited = "로그에 남으면 안 되는 고친 글이댜.";
        String suggested = "로그에 남으면 안 되는 고친 글이다.";
        String bookId = MySentenceSetup.addBook(user, "로그를 보는 책");
        Done done = My05AiSetup.complete(
                user, new WorkerResults(dataSource), bookId, page, List.of(Range.of(2)), List.of());
        String id = new My05AiRows(dataSource).fromIdx(done.sessionId(), 2);
        corrector().answerNext(suggested);
        corrector().failNext();

        JsonNode correction;
        String logs;
        try (LogCapture capture = LogCapture.start()) {
            capture.mark("고치기 로그 모으기 시작");
            expectJson(
                    user.api()
                            .patch()
                            .uri("/highlights/{highlightId}", id)
                            .contentType(MediaType.APPLICATION_JSON)
                            .body(Map.of("editedText", edited, "editMethod", "manual"))
                            .exchange(),
                    200);
            correction = expectJson(My05AiRequests.correct(user, id), 200);
            expectError(My05AiRequests.correct(user, id), 503, "AI_CORRECTION_UNAVAILABLE");
            logs = capture.text();
        }

        assertThat(correction.get("changed").asBoolean()).isTrue();
        assertThat(correction.get("suggestedText").asString()).isEqualTo(suggested);
        assertThat(corrector().calls()).isEqualTo(2);
        assertThat(corrector().lastRequest().contexts()).isNotEmpty();

        assertThat(logs).contains("고치기 로그 모으기 시작");
        assertThat(logs).doesNotContain(original).doesNotContain(edited).doesNotContain(suggested);
        for (String sentence : page) {
            assertThat(logs).doesNotContain(sentence);
        }
    }
}
