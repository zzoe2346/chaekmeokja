package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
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
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * 한 줄 감상 상한 설정({@code chaekmeokja.policies.feeling-memo-max-length})을 기본 500이 아닌 350으로 바꾼 컨텍스트에서
 * {@code PUT /highlights/{id}/feeling} 검사와 {@code GET /app-config}의 {@code feelingMemoMaxLength}가 함께 350을 따른다. 기본 컨텍스트는
 * {@link FeelMemoLimit500Test}. 컨텍스트가 하나 더 뜨므로 연결 풀을 작게 두고 쉬는 연결을 남기지 않는다.
 */
@TestPropertySource(
        properties = {
            "chaekmeokja.policies.feeling-memo-max-length=350",
            "spring.datasource.hikari.maximum-pool-size=2",
            "spring.datasource.hikari.minimum-idle=0",
            "spring.datasource.hikari.idle-timeout=10000"
        })
class FeelMemoLimitConfiguredTest extends AcceptanceTest {

    private static final String MEMO_MAX_KEY = "chaekmeokja.policies.feeling-memo-max-length";

    @Autowired
    private DataSource dataSource;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "SEO-214 설정 feeling-memo-max-length를 350으로 바꾸면 → GET /app-config feelingMemoMaxLength 350, PUT memo 351자·500자 → 422 VALIDATION_FAILED / 대조: memo 350자 → 200")
    void settingDrivesValidationAndAppConfig() {
        assertThat(environment.getProperty(MEMO_MAX_KEY, Integer.class))
                .as(MEMO_MAX_KEY)
                .isEqualTo(350);

        JsonNode policies =
                expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");
        assertThat(policies.has("feelingMemoMaxLength"))
                .as("policies.feelingMemoMaxLength")
                .isTrue();
        assertThat(policies.get("feelingMemoMaxLength").isInt()).as("정수").isTrue();
        assertThat(policies.get("feelingMemoMaxLength").asInt()).isEqualTo(350);

        TestUser user = signUp();
        String id = sentence(user, "350자 설정 감상 책", "350자 설정 감상을 남길 문장");
        expectJson(save(user, id, 4, List.of("insight"), "먼저 남긴 감상"), 200);

        for (int bad : List.of(351, 500)) {
            JsonNode error =
                    expectError(save(user, id, 4, List.of("insight"), "가".repeat(bad)), 422, "VALIDATION_FAILED");
            assertThat(error.path("details").path("fields").path("memo").asString())
                    .as("memo " + bad + "자")
                    .isNotBlank();
            assertThat(expectJson(detail(user, id), 200)
                            .get("feeling")
                            .get("memo")
                            .asString())
                    .as("memo " + bad + "자")
                    .isEqualTo("먼저 남긴 감상");
        }

        String max = "나".repeat(350);
        assertThat(expectJson(save(user, id, 4, List.of("insight"), max), 200)
                        .get("feeling")
                        .get("memo")
                        .asString())
                .isEqualTo(max);
        assertThat(expectJson(detail(user, id), 200).get("feeling").get("memo").asString())
                .isEqualTo(max);
    }

    /** 이 사용자의 새 책·세션에서 이 글 하나를 남기고 그 문장 ID(hl_…) */
    private String sentence(TestUser user, String title, String text) {
        Completed c = MySentenceSetup.complete(
                user, new WorkerResults(dataSource), MySentenceSetup.addBook(user, title), Page.of(text));
        return new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
    }
}
