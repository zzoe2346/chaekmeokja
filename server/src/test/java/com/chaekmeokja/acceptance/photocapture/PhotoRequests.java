package com.chaekmeokja.acceptance.photocapture;

import com.chaekmeokja.acceptance.support.TestUser;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 사진 인수 테스트가 함께 쓰는 요청.
 */
final class PhotoRequests {

    /** JDK HttpClient가 직접 정하는 헤더. 붙이면 예외가 나므로 건너뛴다(Content-Length는 본문 길이로 붙는다) */
    private static final Set<String> RESTRICTED_HEADERS =
            Set.of("content-length", "host", "connection", "expect", "upgrade");

    private static final HttpClient HTTP = HttpClient.newHttpClient();

    private PhotoRequests() {}

    /** 예시 등록 본문. 선택 칸은 null로 둔다. 고칠 칸은 돌려받은 맵에서 바꾼다 */
    static Map<String, Object> body(int shotOrder, long byteSize) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", byteSize);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", null);
        body.put("clientOcr", null);
        return body;
    }

    /** {@code POST /sessions/{sessionId}/photos}를 새 {@code Idempotency-Key}로 */
    static RestTestClient.ResponseSpec register(TestUser user, String sessionId, Map<String, Object> body) {
        return register(user, sessionId, UUID.randomUUID().toString(), body);
    }

    /** {@code POST /sessions/{sessionId}/photos}를 이 {@code Idempotency-Key}로 */
    static RestTestClient.ResponseSpec register(
            TestUser user, String sessionId, String idempotencyKey, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/photos", sessionId)
                .header("Idempotency-Key", idempotencyKey)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** {@code POST /sessions/{sessionId}/photos}를 {@code Idempotency-Key} 없이 */
    static RestTestClient.ResponseSpec registerWithoutKey(TestUser user, String sessionId, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/photos", sessionId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** {@code POST /photos/{photoId}/uploaded}(본문 없음) */
    static RestTestClient.ResponseSpec uploaded(TestUser user, String photoId) {
        return user.api().post().uri("/photos/{photoId}/uploaded", photoId).exchange();
    }

    /** {@code PATCH /photos/{photoId}}. 본문은 그대로 보낸다({@code pageNumber}가 없으면 {@code {}}) */
    static RestTestClient.ResponseSpec patch(TestUser user, String photoId, Map<String, ?> body) {
        return patch(user.api(), photoId, body);
    }

    /** {@code PATCH /photos/{photoId}}를 이 클라이언트로(토큰 없는 {@code api()}로 부를 때) */
    static RestTestClient.ResponseSpec patch(RestTestClient client, String photoId, Map<String, ?> body) {
        return client.patch()
                .uri("/photos/{photoId}", photoId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /**
     * 등록 응답의 {@code uploadUrl}로 저장소에 직접 PUT하고 저장소의 HTTP 상태를 돌려준다. 앱이 하는 그대로
     * {@code uploadHeaders}를 붙이고, Content-Length는 보낸 바이트 수다.
     */
    static int upload(JsonNode registered, byte[] content) {
        HttpRequest.Builder request = HttpRequest.newBuilder(
                        URI.create(registered.get("uploadUrl").asString()))
                .PUT(HttpRequest.BodyPublishers.ofByteArray(content));
        for (Map.Entry<String, JsonNode> header :
                registered.get("uploadHeaders").properties()) {
            if (!RESTRICTED_HEADERS.contains(header.getKey().toLowerCase())) {
                request.header(header.getKey(), header.getValue().asString());
            }
        }
        try {
            return HTTP.send(request.build(), HttpResponse.BodyHandlers.discarding())
                    .statusCode();
        } catch (IOException e) {
            throw new IllegalStateException("저장소에 올리지 못했다", e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        }
    }
}
