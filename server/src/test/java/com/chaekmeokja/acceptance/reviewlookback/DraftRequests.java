package com.chaekmeokja.acceptance.reviewlookback;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 임시 저장 요청과
 * 조회의 {@code If-None-Match}("GET /sessions/{sessionId}/review"의 {@code ETag}).
 */
final class DraftRequests {

    private DraftRequests() {}

    /** {@code PUT /sessions/{sessionId}/review/photos/{photoId}}를 이 본문으로 */
    static RestTestClient.ResponseSpec put(TestUser user, String sessionId, String photoId, Map<String, Object> body) {
        return user.api()
                .put()
                .uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 고른 범위만 있는 본문({@code manualTexts: []}, {@code skipped: false}, {@code pageNumber} 키 없음) */
    static Map<String, Object> selections(int[]... ranges) {
        return body(ranges(ranges), List.of(), false);
    }

    /** 이 세 칸의 본문({@code pageNumber} 키 없음) */
    static Map<String, Object> body(List<Map<String, Object>> selections, List<String> manualTexts, boolean skipped) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("selections", selections);
        body.put("manualTexts", manualTexts);
        body.put("skipped", skipped);
        return body;
    }

    /** {@code {start, end}} 쌍들을 {@code selections} 배열로 */
    static List<Map<String, Object>> ranges(int[]... ranges) {
        List<Map<String, Object>> list = new ArrayList<>();
        for (int[] r : ranges) {
            Map<String, Object> range = new LinkedHashMap<>();
            range.put("start", r[0]);
            range.put("end", r[1]);
            list.add(range);
        }
        return list;
    }

    /** {@code {start, end}} 한 쌍 */
    static int[] range(int start, int end) {
        return new int[] {start, end};
    }

    /** {@code draft.selections}(조회나 PUT 응답의) 를 {@code [start, end]} 목록으로 */
    static List<List<Integer>> selectionsOf(JsonNode draft) {
        List<List<Integer>> list = new ArrayList<>();
        draft.get("selections")
                .forEach(s ->
                        list.add(List.of(s.get("start").asInt(), s.get("end").asInt())));
        return list;
    }

    /** {@code If-None-Match}를 붙인 {@code GET /sessions/{sessionId}/review} */
    static RestTestClient.ResponseSpec getIfNoneMatch(TestUser user, String sessionId, String etag) {
        return user.api()
                .get()
                .uri("/sessions/{sessionId}/review", sessionId)
                .header("If-None-Match", etag)
                .exchange();
    }
}
