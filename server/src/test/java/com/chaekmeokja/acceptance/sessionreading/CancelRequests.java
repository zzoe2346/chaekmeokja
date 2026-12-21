package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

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
 * 세션 취소 테스트의 요청. 취소({@code POST /sessions/{sessionId}/cancel})와, 취소할 세션에 사진을 넣는 준비 요청.
 * photocapture 패키지의 사진 도우미는 package-private이라 필요한 만큼 따로 둔다.
 */
final class CancelRequests {

    /** 예시 사진 크기 */
    static final long BYTE_SIZE = 812345;

    /** JDK HttpClient가 직접 정하는 헤더. 붙이면 예외가 나므로 건너뛴다 */
    private static final Set<String> RESTRICTED_HEADERS =
            Set.of("content-length", "host", "connection", "expect", "upgrade");

    private static final HttpClient HTTP = HttpClient.newHttpClient();

    private CancelRequests() {}

    /** {@code POST /sessions/{sessionId}/cancel}(본문 없음) */
    static RestTestClient.ResponseSpec cancel(TestUser user, String sessionId) {
        return cancel(user.api(), sessionId);
    }

    /** {@code POST /sessions/{sessionId}/cancel}을 이 클라이언트로(남·토큰 없는 클라이언트로 부를 때) */
    static RestTestClient.ResponseSpec cancel(RestTestClient client, String sessionId) {
        return client.post().uri("/sessions/{sessionId}/cancel", sessionId).exchange();
    }

    /** {@code POST /sessions/{sessionId}/photos}를 새 {@code Idempotency-Key}로, 예시 본문(이 shotOrder)으로 */
    static RestTestClient.ResponseSpec register(TestUser user, String sessionId, int shotOrder) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", BYTE_SIZE);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", null);
        body.put("clientOcr", null);
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/photos", sessionId)
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 등록만 한(registered) 사진의 ID(ph_…) */
    static String registeredPhoto(TestUser user, String sessionId, int shotOrder) {
        return expectJson(register(user, sessionId, shotOrder), 201)
                .get("photoId")
                .asString();
    }

    /** 등록하고 저장소에 올린 뒤 완료 통보까지 해 queued(작업 행 있음)로 만든 사진의 ID(ph_…) */
    static String queuedPhoto(TestUser user, String sessionId, int shotOrder) {
        JsonNode registered = expectJson(register(user, sessionId, shotOrder), 201);
        String photoId = registered.get("photoId").asString();
        int stored = upload(registered, new byte[(int) BYTE_SIZE]);
        if (stored != 200) {
            throw new IllegalStateException("저장소 PUT이 " + stored + "였다");
        }
        expectJson(uploaded(user, photoId), 202);
        return photoId;
    }

    /** {@code POST /photos/{photoId}/uploaded}(본문 없음) */
    static RestTestClient.ResponseSpec uploaded(TestUser user, String photoId) {
        return user.api().post().uri("/photos/{photoId}/uploaded", photoId).exchange();
    }

    /** 등록 응답의 {@code uploadUrl}로 저장소에 직접 PUT하고 저장소의 HTTP 상태를 돌려준다 */
    private static int upload(JsonNode registered, byte[] content) {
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
