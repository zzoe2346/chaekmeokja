package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 되짚어 보기 완료 요청.
 * 본문 없이 {@code Idempotency-Key}만 붙인다. 같은 키 다시 보내기는 뒤 단위 몫이라 여기서는 부를 때마다 새 UUID를 쓴다.
 */
final class CompleteRequests {

    private CompleteRequests() {}

    /** 새 {@code Idempotency-Key}(UUID)로 완료 */
    static RestTestClient.ResponseSpec complete(TestUser user, String sessionId) {
        return completeWithKey(user, sessionId, UUID.randomUUID().toString());
    }

    /** 이 {@code Idempotency-Key}로 완료. {@code null}이면 헤더를 붙이지 않는다 */
    static RestTestClient.ResponseSpec completeWithKey(TestUser user, String sessionId, String key) {
        RestTestClient.RequestBodySpec request =
                user.api().post().uri("/sessions/{sessionId}/review/complete", sessionId);
        if (key != null) {
            request = request.header("Idempotency-Key", key);
        }
        return request.exchange();
    }

    /** 새 키로 완료한 응답 본문(200) */
    static JsonNode completed(TestUser user, String sessionId) {
        return expectJson(complete(user, sessionId), 200);
    }

    /** 응답의 {@code highlightIds}(hl_…), 나온 순서대로 */
    static List<String> highlightIds(JsonNode completed) {
        List<String> ids = new ArrayList<>();
        completed.get("highlightIds").forEach(id -> ids.add(id.asString()));
        return ids;
    }
}
