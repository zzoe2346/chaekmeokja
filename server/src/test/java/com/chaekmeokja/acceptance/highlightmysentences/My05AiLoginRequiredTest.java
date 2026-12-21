package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;

/**
 * 내 문장 API 여섯 개 모두 로그인 필요( highlight API). 토큰이 없으면 문장 ID는
 * 있는 것처럼 보이는 아무 값이어도 401이다(대상을 찾기 전에 난다).
 * <p>
 * 대조: 같은 요청을 토큰과 함께 내 문장에 보내면 401이 아니고 각 API의 성공 상태다. 없는 경로도 토큰 없이는 401이라, 대조가 있어야 여섯 API가
 * 실제로 있는지까지 본다. 지우기는 다른 요청을 막지 않게 맨 뒤에 둔다.
 */
class My05AiLoginRequiredTest extends TextCorrectorTest {

    private static final String HIGHLIGHT = "hl_" + UUID.randomUUID().toString().replace("-", "");

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V63 로그인 필요: 여섯 API 모두 토큰이 없으면 401 UNAUTHORIZED. 대조: 토큰과 함께 내 문장이면 성공")
    void allHighlightApisRequireLogin() {
        expectLoginRequired(api(), c -> c.get().uri("/highlights").exchange());
        expectLoginRequired(
                api(), c -> c.get().uri("/highlights/{highlightId}", HIGHLIGHT).exchange());
        expectLoginRequired(
                api(),
                c -> c.get().uri("/highlights/{highlightId}/similar", HIGHLIGHT).exchange());
        expectLoginRequired(
                api(),
                c -> c.patch()
                        .uri("/highlights/{highlightId}", HIGHLIGHT)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("editedText", "고친 글", "editMethod", "manual"))
                        .exchange());
        expectLoginRequired(
                api(),
                c -> c.delete().uri("/highlights/{highlightId}", HIGHLIGHT).exchange());
        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/highlights/{highlightId}/ai-correction", HIGHLIGHT)
                        .exchange());

        // 대조: 토큰과 함께 내 문장
        TestUser user = signUp();
        String text = "로그인해야 볼 수 있는 문장이다.";
        String bookId = MySentenceSetup.addBook(user, "로그인한 사람의 책");
        Completed c = MySentenceSetup.complete(user, new WorkerResults(dataSource), bookId, Page.of(text));
        String id = new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
        corrector().echo();

        user.api().get().uri("/highlights").exchange().expectStatus().isEqualTo(200);
        user.api()
                .get()
                .uri("/highlights/{highlightId}", id)
                .exchange()
                .expectStatus()
                .isEqualTo(200);
        user.api()
                .get()
                .uri("/highlights/{highlightId}/similar", id)
                .exchange()
                .expectStatus()
                .isEqualTo(200);
        user.api()
                .patch()
                .uri("/highlights/{highlightId}", id)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("editedText", "로그인해야 고칠 수 있는 문장이다.", "editMethod", "manual"))
                .exchange()
                .expectStatus()
                .isEqualTo(200);
        My05AiRequests.correct(user, id).expectStatus().isEqualTo(200);
        user.api()
                .delete()
                .uri("/highlights/{highlightId}", id)
                .exchange()
                .expectStatus()
                .isEqualTo(204);
        assertThat(corrector().calls()).isEqualTo(1);
    }
}
