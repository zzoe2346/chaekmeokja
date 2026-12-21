package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 되짚어 보기 테스트의 준비에 쓰는 책·세션·사진 요청.
 * 다른 패키지의 같은 도우미는 package-private이라 필요한 만큼 따로 둔다.
 */
final class ReviewSetup {

    static final long BYTE_SIZE = 812345;

    private ReviewSetup() {}

    /** 책을 하나 넣고 그 책으로 세션을 시작해 세션 ID(se_…)를 돌려준다 */
    static String startSession(TestUser user) {
        RestTestClient.ResponseSpec book = user.api()
                .post()
                .uri("/books")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("title", "되짚어 볼 책"))
                .exchange();
        String bookId = expectJson(book, 201).get("id").asString();
        RestTestClient.ResponseSpec session = user.api()
                .post()
                .uri("/sessions")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("bookId", bookId))
                .exchange();
        return expectJson(session, 201).get("id").asString();
    }

    /** 이 {@code shotOrder}로 사진을 등록하고(새 {@code Idempotency-Key}) 사진 ID(ph_…)를 돌려준다 */
    static String registerPhoto(TestUser user, String sessionId, int shotOrder) {
        return expectJson(register(user, sessionId, photoBody(shotOrder, null)), 201)
                .get("photoId")
                .asString();
    }

    /** 이 사진을 다시 찍어 등록하고(REV-08, {@code replacesPhotoId}) 새 사진 ID(ph_…)를 돌려준다 */
    static String retakePhoto(TestUser user, String sessionId, String replacesPhotoId) {
        return expectJson(register(user, sessionId, photoBody(1, replacesPhotoId)), 201)
                .get("photoId")
                .asString();
    }

    /** {@code POST /sessions/{sessionId}/end}({@code {}}). 사진이 있으면 세션은 {@code reviewing}이 된다 */
    static JsonNode endSession(TestUser user, String sessionId) {
        return expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange(),
                200);
    }

    private static RestTestClient.ResponseSpec register(TestUser user, String sessionId, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/photos", sessionId)
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    private static Map<String, Object> photoBody(int shotOrder, String replacesPhotoId) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", BYTE_SIZE);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", replacesPhotoId);
        body.put("clientOcr", null);
        return body;
    }
}
