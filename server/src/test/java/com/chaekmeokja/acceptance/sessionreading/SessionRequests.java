package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 독서 세션 인수 테스트가 함께 쓰는 요청.
 */
final class SessionRequests {

    private SessionRequests() {}

    /** {@code POST /sessions} {@code { "bookId": … }} */
    static RestTestClient.ResponseSpec start(TestUser user, String bookId) {
        return start(user, Map.of("bookId", bookId));
    }

    /** {@code POST /sessions}를 이 본문으로 */
    static RestTestClient.ResponseSpec start(TestUser user, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/sessions")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 세션을 시작하고 그 ID(se_…)를 돌려준다 */
    static String startId(TestUser user, String bookId) {
        return expectJson(start(user, bookId), 201).get("id").asString();
    }

    /** {@code GET /sessions/{sessionId}} */
    static RestTestClient.ResponseSpec get(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}", sessionId).exchange();
    }

    /** {@code POST /sessions/{sessionId}/end}를 {@code endedAt} 없이({@code {}}) */
    static RestTestClient.ResponseSpec end(TestUser user, String sessionId) {
        return end(user, sessionId, Map.of());
    }

    /** {@code POST /sessions/{sessionId}/end} {@code { "endedAt": … }} */
    static RestTestClient.ResponseSpec endAt(TestUser user, String sessionId, String endedAt) {
        return end(user, sessionId, Map.of("endedAt", endedAt));
    }

    static RestTestClient.ResponseSpec end(TestUser user, String sessionId, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/end", sessionId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }
}
