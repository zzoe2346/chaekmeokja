package com.chaekmeokja.acceptance.reviewlookback;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 키를 정해 보내는 사진 등록.
 * {@link ReviewSetup#registerPhoto}는 부를 때마다 새 키를 쓰고 201만 받아, 같은 키 재등록과 409를 볼 수 없어 따로 둔다.
 * 본문은 {@link ReviewSetup}과 같은 모양이다.
 */
final class KeyedPhotoRequests {

    private KeyedPhotoRequests() {}

    /** 이 {@code Idempotency-Key}와 {@code shotOrder}로 사진 등록 */
    static RestTestClient.ResponseSpec register(TestUser user, String sessionId, String key, int shotOrder) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/photos", sessionId)
                .header("Idempotency-Key", key)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body(shotOrder))
                .exchange();
    }

    /** {@code GET /sessions/{sessionId}} */
    static RestTestClient.ResponseSpec session(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}", sessionId).exchange();
    }

    private static Map<String, Object> body(int shotOrder) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", ReviewSetup.BYTE_SIZE);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", null);
        body.put("clientOcr", null);
        return body;
    }
}
