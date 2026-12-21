package com.chaekmeokja.acceptance.highlightmysentences;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 문장 감상(울림·감정·한 줄 감상) 요청.
 * 본문에 {@code null} 값과 키 없음을 모두 보내야 해서 {@link Map#of}가 아닌 {@link LinkedHashMap}으로 만든다.
 */
final class FeelRequests {

    private FeelRequests() {}

    /** {@code PUT /highlights/{highlightId}/feeling}에 이 본문 */
    static RestTestClient.ResponseSpec put(TestUser user, String highlightId, Map<String, Object> body) {
        return user.api()
                .put()
                .uri("/highlights/{highlightId}/feeling", highlightId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** {@code { "rating": <울림>, "emotions": <감정>, "memo": <감상> }}. 세 칸 모두 키가 있고 값은 null일 수 있다 */
    static Map<String, Object> body(Integer rating, List<String> emotions, String memo) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("rating", rating);
        body.put("emotions", emotions);
        body.put("memo", memo);
        return body;
    }

    /** {@code PUT}으로 이 울림·감정·감상 */
    static RestTestClient.ResponseSpec save(
            TestUser user, String highlightId, Integer rating, List<String> emotions, String memo) {
        return put(user, highlightId, body(rating, emotions, memo));
    }

    /** {@code GET /highlights/{highlightId}}(MY-03) */
    static RestTestClient.ResponseSpec detail(TestUser user, String highlightId) {
        return user.api().get().uri("/highlights/{highlightId}", highlightId).exchange();
    }

    /** {@code feeling.emotions}의 값, 나온 순서대로 */
    static List<String> emotions(JsonNode feeling) {
        List<String> keys = new ArrayList<>();
        feeling.get("emotions").forEach(key -> keys.add(key.asString()));
        return keys;
    }
}
