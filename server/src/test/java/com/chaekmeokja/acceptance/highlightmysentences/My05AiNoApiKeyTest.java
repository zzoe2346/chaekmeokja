package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * API 키 없이 띄운 서버( common Anthropic 클라이언트,
 * 키 설정 {@code chaekmeokja.llm.api-key}). 가짜 없이 실제 교정 구현을 쓴다. 키를 빈 값으로 두는 것이 이 테스트의 입력이라 여기서 정한다
 * (개발자 환경 변수의 키가 끼지 않게).
 * <p>
 * 503을 기대하므로 다시 보내지 않는 JDK 클라이언트로 부른다(기본 클라이언트는 503이면 다시 보낸다, {@code NoRetryApi}).
 */
class My05AiNoApiKeyTest extends AcceptanceTest {

    @DynamicPropertySource
    static void noApiKey(DynamicPropertyRegistry registry) {
        registry.add("chaekmeokja.llm.api-key", () -> "");
        // 컨텍스트가 하나 더 뜬다. 테스트 DB 연결 수가 모자라지 않게 풀을 작게
        registry.add("spring.datasource.hikari.maximum-pool-size", () -> "2");
    }

    @LocalServerPort
    private int port;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V51 API 키가 빈 설정으로 띄움 → 서버가 뜨고, ai-correction → 503 AI_CORRECTION_UNAVAILABLE")
    void emptyApiKeyIsUnavailable() {
        // 서버가 떴다: 로그인과 다른 기능이 된다
        expectJson(api().get().uri("/app-config").exchange(), 200);
        TestUser user = signUp();
        String text = "키 없이 고쳐 보려는 문장이다.";
        String bookId = MySentenceSetup.addBook(user, "키 없는 책");
        Completed c = MySentenceSetup.complete(user, new WorkerResults(dataSource), bookId, Page.of(text));
        String id = new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
        My05AiRows rows = new My05AiRows(dataSource);
        Map<String, Object> before = rows.highlight(id);

        RestTestClient noRetry = RestTestClient.bindToServer(new JdkClientHttpRequestFactory())
                .baseUrl("http://localhost:" + port + "/v1")
                .defaultHeader("Authorization", "Bearer " + user.accessToken())
                .build();
        expectError(
                noRetry.post()
                        .uri("/highlights/{highlightId}/ai-correction", id)
                        .exchange(),
                503,
                "AI_CORRECTION_UNAVAILABLE");

        assertThat(rows.highlight(id)).isEqualTo(before);
    }
}
