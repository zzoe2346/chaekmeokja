package com.chaekmeokja.acceptance.highlightmysentences;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.List;
import java.util.StringJoiner;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 연관 있는 문장 테스트의 준비와 요청(Verify 머리말).
 * <p>
 * 임베딩은 워커가 쓰는데 워커 코드는 이 작업 밖이라(intent "Out of scope"), 워커처럼 {@code highlights.embedding}·
 * {@code embedding_model}을 SQL로 쓴다.
 * <p>
 * 점수를 손으로 정하려고 앞 몇 칸만 쓰는 1024차원 벡터를 쓴다. 대상은 {@link #TARGET}(첫 칸만 1)이고, 후보는 첫 칸을
 * {@code a}, 길이를 {@code n}으로 둔 정수 벡터라 코사인이 정확히 {@code a / n}이다. 정수와 길이 제곱이 작아 float로도
 * 정확히 계산되므로 경계값(0.5)이 반올림 오차로 흔들리지 않는다.
 */
final class My04SimilarSetup {

    /** 워커가 쓰는 모델 이름(ADR 0025) */
    static final String MODEL = "voyage-4-lite";

    /** 다른 모델 이름. 모델을 바꾸는 중의 옛 임베딩 */
    static final String OTHER_MODEL = "voyage-3-lite";

    /** 대상 문장의 벡터 */
    static final int[] TARGET = {1};

    /** 대상과 코사인 0.95: 19 / √(361+36+1+1+1) = 19/20 */
    static final int[] SCORE_95 = {19, 6, 1, 1, 1};

    /** 대상과 코사인 0.9: 9 / √(81+9+9+1) = 9/10 */
    static final int[] SCORE_90 = {9, 3, 3, 1};

    /** 대상과 코사인 0.8: 4 / √(16+9) = 4/5 */
    static final int[] SCORE_80 = {4, 3};

    /** 대상과 코사인 0.7: 7 / √(49+49+1+1) = 7/10 */
    static final int[] SCORE_70 = {7, 7, 1, 1};

    /** 대상과 코사인 0.6: 3 / √(9+16) = 3/5 */
    static final int[] SCORE_60 = {3, 4};

    /** 대상과 코사인 정확히 0.5: 1 / √4 = 1/2 */
    static final int[] SCORE_50 = {1, 1, 1, 1};

    /** 대상과 코사인 0.49: 49 / √(2401+7569+25+4+1) = 49/100 */
    static final int[] SCORE_49 = {49, 87, 5, 2, 1};

    /** 대상과 코사인 0.3: 3 / √(9+81+9+1) = 3/10 */
    static final int[] SCORE_30 = {3, 9, 3, 1};

    /** 대상과 코사인 0.8349: 8349 / √(69705801+30294016+169+9+4+1) = 8349/10000 */
    static final int[] SCORE_8349 = {8349, 5504, 13, 3, 2, 1};

    private static final int DIMENSIONS = 1024;

    private final JdbcTemplate jdbc;

    My04SimilarSetup(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 문장(hl_…)에 {@link #MODEL}로 만든 이 벡터의 임베딩을 쓴다 */
    void embed(String highlightPublicId, int[] leading) {
        embed(highlightPublicId, leading, MODEL);
    }

    /** 이 문장(hl_…)에 이 모델로 만든 이 벡터의 임베딩을 쓴다. 남은 칸은 0 */
    void embed(String highlightPublicId, int[] leading, String model) {
        int updated = jdbc.update(
                "UPDATE highlights SET embedding = ?::vector, embedding_model = ? WHERE public_id = ?",
                vector(leading),
                model,
                highlightPublicId);
        if (updated != 1) {
            throw new IllegalStateException("준비: 문장 행이 없다");
        }
    }

    /** {@code GET /highlights/{highlightId}/similar} */
    static RestTestClient.ResponseSpec similar(TestUser user, String highlightId) {
        return user.api()
                .get()
                .uri("/highlights/{highlightId}/similar", highlightId)
                .exchange();
    }

    /** 응답의 {@code items[].id}, 나온 순서대로 */
    static List<String> itemIds(JsonNode body) {
        List<String> ids = new ArrayList<>();
        body.get("items").forEach(item -> ids.add(item.get("id").asString()));
        return ids;
    }

    /** 응답의 {@code items[].score}, 나온 순서대로 */
    static List<Double> scores(JsonNode body) {
        List<Double> scores = new ArrayList<>();
        body.get("items").forEach(item -> scores.add(item.get("score").asDouble()));
        return scores;
    }

    private static String vector(int[] leading) {
        StringJoiner joiner = new StringJoiner(",", "[", "]");
        for (int i = 0; i < DIMENSIONS; i++) {
            joiner.add(i < leading.length ? Integer.toString(leading[i]) : "0");
        }
        return joiner.toString();
    }
}
