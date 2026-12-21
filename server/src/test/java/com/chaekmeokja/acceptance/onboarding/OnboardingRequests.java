package com.chaekmeokja.acceptance.onboarding;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.UUID;
import java.util.function.Function;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/** 온보딩 인수 테스트가 함께 쓰는 요청 */
final class OnboardingRequests {

    private OnboardingRequests() {}

    /** {@code POST /auth/guest}, 본문 없음 */
    static RestTestClient.ResponseSpec guest(RestTestClient anonymous) {
        return anonymous.post().uri("/auth/guest").exchange();
    }

    /** 손님으로 시작한 사용자(200). 공급자 사용자가 없어 {@code identity}는 {@code null}이다 */
    static TestUser guestUser(RestTestClient anonymous, Function<String, RestTestClient> withToken) {
        JsonNode body = expectJson(guest(anonymous), 200);
        String accessToken = body.get("accessToken").asString();
        return new TestUser(
                body.get("user").get("id").asString(),
                accessToken,
                body.get("refreshToken").asString(),
                null,
                withToken.apply(accessToken));
    }

    /** {@code GET /me}(200) */
    static JsonNode me(RestTestClient client) {
        return expectJson(client.get().uri("/me").exchange(), 200);
    }

    /** {@code POST /onboarding/sample-book} */
    static RestTestClient.ResponseSpec sampleBook(TestUser user) {
        return user.api().post().uri("/onboarding/sample-book").exchange();
    }

    /** {@code GET /sessions/{id}/review} */
    static RestTestClient.ResponseSpec review(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}/review", sessionId).exchange();
    }

    /** {@code POST /sessions/{id}/review/complete}, 새 키 */
    static RestTestClient.ResponseSpec complete(TestUser user, String sessionId) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/review/complete", sessionId)
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .exchange();
    }

    /** {@code GET /sessions/{id}/summary} */
    static RestTestClient.ResponseSpec summary(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}/summary", sessionId).exchange();
    }
}
