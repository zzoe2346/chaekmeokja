package com.chaekmeokja.acceptance.highlightmysentences;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 문장 고치기 요청.
 * 본문에 {@code null} 값과 키 없음을 모두 보내야 해서 {@link Map#of}가 아닌 {@link LinkedHashMap}으로 만든다.
 */
final class My05EditRequests {

    private My05EditRequests() {}

    /** {@code PATCH /highlights/{highlightId}}에 이 본문 */
    static RestTestClient.ResponseSpec patch(TestUser user, String highlightId, Map<String, Object> body) {
        return user.api()
                .patch()
                .uri("/highlights/{highlightId}", highlightId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** {@code { "editedText": <글>, "editMethod": <방법> }}. 글은 null일 수 있다 */
    static Map<String, Object> body(String editedText, String editMethod) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("editedText", editedText);
        body.put("editMethod", editMethod);
        return body;
    }

    /** {@code PATCH}로 이 글을 이 방법으로 */
    static RestTestClient.ResponseSpec edit(TestUser user, String highlightId, String editedText, String editMethod) {
        return patch(user, highlightId, body(editedText, editMethod));
    }

    /** {@code GET /highlights/{highlightId}}(MY-03) */
    static RestTestClient.ResponseSpec detail(TestUser user, String highlightId) {
        return user.api().get().uri("/highlights/{highlightId}", highlightId).exchange();
    }
}
