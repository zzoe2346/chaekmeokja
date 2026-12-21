package com.chaekmeokja.acceptance.highlightmysentences;

import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;
import org.springframework.test.web.servlet.client.EntityExchangeResult;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * AI로 고치기 요청. 본문 없이
 * 보낸다. 503·429를 기대하므로 다시 보내지 않는 클라이언트({@link NoRetryApi})로 보낸다. 기본 클라이언트는 503·429를 받으면 다시 보내
 * 서버가 두 번 불리고 횟수도 두 번 오른다.
 */
final class My05AiRequests {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private My05AiRequests() {}

    /** {@code POST /highlights/{highlightId}/ai-correction} */
    static RestTestClient.ResponseSpec correct(TestUser user, String highlightId) {
        return NoRetryApi.of(user)
                .post()
                .uri("/highlights/{highlightId}/ai-correction", highlightId)
                .exchange();
    }

    /** 상태, 본문, {@code Retry-After} 헤더만 남긴 응답. 동시 요청이나 헤더를 함께 볼 때 쓴다 */
    record Result(int status, JsonNode body, String retryAfter) {

        /** 에러 본문의 {@code code}. 없으면 null */
        String code() {
            JsonNode code = body.get("code");
            return code == null ? null : code.asString();
        }
    }

    /** {@link #correct}를 보내고 {@link Result}로 */
    static Result call(TestUser user, String highlightId) {
        EntityExchangeResult<byte[]> result = correct(user, highlightId).returnResult(byte[].class);
        byte[] bytes = result.getResponseBody();
        JsonNode body = bytes == null || bytes.length == 0 ? JSON.missingNode() : JSON.readTree(bytes);
        return new Result(
                result.getStatus().value(), body, result.getResponseHeaders().getFirst("Retry-After"));
    }
}
