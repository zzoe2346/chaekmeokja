package com.chaekmeokja.acceptance.support;

import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 상태와 JSON 본문만 남긴 응답. 동시 요청 테스트처럼 응답을 모았다가 나중에 확인할 때 쓴다.
 * 바로 확인할 때는 {@link ApiAssertions#expectJson}이 낫다.
 *
 * @param body 본문이 없거나 JSON이 아니면 빈 노드(missing)
 */
public record ApiResponse(int status, JsonNode body) {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    public static ApiResponse of(RestTestClient.ResponseSpec response) {
        var result = response.returnResult(byte[].class);
        return new ApiResponse(result.getStatus().value(), parse(result.getResponseBody()));
    }

    static JsonNode parse(byte[] body) {
        if (body == null || body.length == 0) {
            return JSON.missingNode();
        }
        try {
            return JSON.readTree(body);
        } catch (RuntimeException e) {
            return JSON.missingNode();
        }
    }
}
