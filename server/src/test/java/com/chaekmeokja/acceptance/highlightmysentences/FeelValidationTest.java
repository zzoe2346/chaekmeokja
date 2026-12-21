package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.emotions;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 감상 본문 검사: 울림은 1~5 또는 null, 감정은 정해진 8개 키 안에서만(같은 키는 하나로), 한 줄 감상은 설정
 * {@code chaekmeokja.policies.feeling-memo-max-length}(500자, 코드 포인트로 셈) 안. 틀리면 422 {@code VALIDATION_FAILED}이고
 * {@code details.fields.<칸>}에 안내가 있으며, 있던 감상은 그대로다.
 */
class FeelValidationTest extends AcceptanceTest {

    private static final String MEMO_MAX_KEY = "chaekmeokja.policies.feeling-memo-max-length";

    /** U+1F600. UTF-16으로는 두 칸이지만 한 글자다 */
    private static final String EMOJI = "😀";

    @Autowired
    private DataSource dataSource;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "FEEL V6 rating 0·6 → 422 VALIDATION_FAILED, details.fields.rating, 있던 감상 그대로 / 대조: rating 1·5·null → 200")
    void ratingMustBeOneToFiveOrNull() {
        TestUser user = signUp();
        String id = sentence(user, "울림을 검사할 책", "울림을 검사할 문장");
        expectJson(save(user, id, 3, List.of("comfort"), "그대로 남을 감상"), 200);

        for (int bad : List.of(0, 6)) {
            JsonNode error =
                    expectError(save(user, id, bad, List.of("insight"), "틀린 울림의 감상"), 422, "VALIDATION_FAILED");
            assertThat(error.path("details").path("fields").path("rating").asString())
                    .as("rating " + bad)
                    .isNotBlank();
            expectUnchanged(user, id, 3, List.of("comfort"), "그대로 남을 감상");
        }

        assertThat(expectJson(save(user, id, 1, List.of("comfort"), "울림 1"), 200)
                        .get("feeling")
                        .get("rating")
                        .asInt())
                .isEqualTo(1);
        assertThat(expectJson(save(user, id, 5, List.of("comfort"), "울림 5"), 200)
                        .get("feeling")
                        .get("rating")
                        .asInt())
                .isEqualTo(5);
        JsonNode none = expectJson(save(user, id, null, List.of("comfort"), "울림 안 고름"), 200)
                .get("feeling");
        assertThat(none.has("rating")).isTrue();
        assertThat(none.get("rating").isNull()).isTrue();
        assertThat(none.get("memo").asString()).isEqualTo("울림 안 고름");
    }

    @Test
    @DisplayName(
            "FEEL V7 emotions에 목록 밖 값(joy, 위로) 또는 섞임([comfort, joy]) → 422 VALIDATION_FAILED, details.fields.emotions, 있던 감상 그대로 / 대조: 8개 키 모두 → 200, 보낸 순서 그대로")
    void emotionsMustBeKnownKeys() {
        TestUser user = signUp();
        String id = sentence(user, "감정을 검사할 책", "감정을 검사할 문장");
        expectJson(save(user, id, 4, List.of("empathy"), "그대로 남을 감정"), 200);

        for (List<String> bad : List.of(List.of("joy"), List.of("위로"), List.of("comfort", "joy"))) {
            JsonNode error = expectError(save(user, id, 2, bad, "틀린 감정의 감상"), 422, "VALIDATION_FAILED");
            assertThat(error.path("details").path("fields").path("emotions").asString())
                    .as(bad.toString())
                    .isNotBlank();
            expectUnchanged(user, id, 4, List.of("empathy"), "그대로 남을 감정");
        }

        List<String> all =
                List.of("resolve", "question", "reflection", "awe", "excitement", "empathy", "insight", "comfort");
        JsonNode saved = expectJson(save(user, id, 4, all, "여덟 감정 모두"), 200).get("feeling");
        assertThat(emotions(saved))
                .containsExactly(
                        "resolve", "question", "reflection", "awe", "excitement", "empathy", "insight", "comfort");
        assertThat(emotions(expectJson(detail(user, id), 200).get("feeling")))
                .containsExactly(
                        "resolve", "question", "reflection", "awe", "excitement", "empathy", "insight", "comfort");
    }

    @Test
    @DisplayName(
            "FEEL V8 emotions [question, awe, question, awe, question] → 200, emotions = [question, awe](같은 키는 하나, 처음 나온 순서)")
    void duplicateEmotionsCountOnce() {
        TestUser user = signUp();
        String id = sentence(user, "감정을 겹쳐 보낼 책", "감정을 겹쳐 보낼 문장");

        JsonNode saved = expectJson(
                        save(user, id, null, List.of("question", "awe", "question", "awe", "question"), "겹친 감정"), 200)
                .get("feeling");

        assertThat(emotions(saved)).containsExactly("question", "awe");
        assertThat(emotions(expectJson(detail(user, id), 200).get("feeling"))).containsExactly("question", "awe");
    }

    @Test
    @DisplayName(
            "FEEL V9 설정 feeling-memo-max-length = 500 / memo 501자 → 422 VALIDATION_FAILED, details.fields.memo, 있던 감상 그대로 / 대조: 500자 → 200, memo 그대로")
    void memoLengthLimitIsSetting() {
        assertThat(environment.getProperty(MEMO_MAX_KEY, Integer.class))
                .as(MEMO_MAX_KEY)
                .isEqualTo(500);
        TestUser user = signUp();
        String id = sentence(user, "감상 길이를 볼 책", "감상 길이를 볼 문장");
        expectJson(save(user, id, 3, List.of("reflection"), "짧은 감상"), 200);

        JsonNode error =
                expectError(save(user, id, 3, List.of("reflection"), "가".repeat(501)), 422, "VALIDATION_FAILED");
        assertThat(error.path("details").path("fields").path("memo").asString()).isNotBlank();
        expectUnchanged(user, id, 3, List.of("reflection"), "짧은 감상");

        String max = "나".repeat(500);
        assertThat(expectJson(save(user, id, 3, List.of("reflection"), max), 200)
                        .get("feeling")
                        .get("memo")
                        .asString())
                .isEqualTo(max);
        assertThat(expectJson(detail(user, id), 200).get("feeling").get("memo").asString())
                .isEqualTo(max);
    }

    @Test
    @DisplayName(
            "FEEL V10 memo 길이는 글자(코드 포인트)로 센다: 이모지 501개 → 422 VALIDATION_FAILED / 대조: 이모지 500개(UTF-16 1000칸) → 200, memo 그대로")
    void memoLengthCountsCodePoints() {
        TestUser user = signUp();
        String id = sentence(user, "이모지 감상 책", "이모지 감상을 남길 문장");

        expectError(save(user, id, null, List.of(), EMOJI.repeat(501)), 422, "VALIDATION_FAILED");
        assertThat(expectJson(detail(user, id), 200).get("feeling").isNull()).isTrue();

        String max = EMOJI.repeat(500);
        assertThat(max.length()).as("준비: UTF-16으로는 1000칸").isEqualTo(1000);
        JsonNode saved = expectJson(save(user, id, null, List.of(), max), 200).get("feeling");
        assertThat(saved.get("memo").asString()).isEqualTo(max);
        assertThat(expectJson(detail(user, id), 200).get("feeling").get("memo").asString())
                .isEqualTo(max);
    }

    /** 이 사용자의 새 책·세션에서 이 글 하나를 남기고 그 문장 ID(hl_…) */
    private String sentence(TestUser user, String title, String text) {
        Completed c = MySentenceSetup.complete(
                user, new WorkerResults(dataSource), MySentenceSetup.addBook(user, title), Page.of(text));
        return new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
    }

    private static void expectUnchanged(TestUser user, String id, int rating, List<String> emotionKeys, String memo) {
        RestTestClient.ResponseSpec response = detail(user, id);
        JsonNode feeling = expectJson(response, 200).get("feeling");
        assertThat(feeling.get("rating").asInt()).isEqualTo(rating);
        assertThat(emotions(feeling)).isEqualTo(emotionKeys);
        assertThat(feeling.get("memo").asString()).isEqualTo(memo);
    }
}
