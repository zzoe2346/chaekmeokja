package com.chaekmeokja.acceptance.reviewlookback;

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
 * 사진의 다른 문장·원본 보기 요청과, 원본 보기를 확인하려고 실제 저장소에 올리고 받는 준비.
 * <p>
 * 원본 주소가 올린 파일을 주는지는 API로 볼 수 없어, 앱처럼 받은 {@code uploadUrl}로 저장소(테스트 SeaweedFS)에 직접 올리고
 * 받은 {@code url}로 직접 GET한다. {@link ReviewSetup}의 등록은 등록 응답을 돌려주지 않아 여기 따로 둔다.
 */
final class PhotoViewRequests {

    /** JDK HttpClient가 직접 정하는 헤더. 붙이면 예외가 나므로 건너뛴다(Content-Length는 본문 길이로 붙는다) */
    private static final Set<String> RESTRICTED_HEADERS =
            Set.of("content-length", "host", "connection", "expect", "upgrade");

    private static final HttpClient HTTP = HttpClient.newHttpClient();

    private PhotoViewRequests() {}

    /** {@code GET /photos/{photoId}/sentences} */
    static RestTestClient.ResponseSpec sentences(TestUser user, String photoId) {
        return user.api().get().uri("/photos/{photoId}/sentences", photoId).exchange();
    }

    /** {@code GET /photos/{photoId}/image} */
    static RestTestClient.ResponseSpec image(TestUser user, String photoId) {
        return user.api().get().uri("/photos/{photoId}/image", photoId).exchange();
    }

    /** 사진을 등록하고(새 {@code Idempotency-Key}) 등록 응답(201)을 돌려준다. 다시 찍기면 {@code replacesPhotoId}를 넣는다 */
    static JsonNode register(TestUser user, String sessionId, int shotOrder, String replacesPhotoId) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", ReviewSetup.BYTE_SIZE);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", replacesPhotoId);
        body.put("clientOcr", null);
        return expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/photos", sessionId)
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(body)
                        .exchange(),
                201);
    }

    /** {@code byteSize}만큼의 사진 바이트. 위치마다 값이 달라 받은 바이트와 비교할 수 있다 */
    static byte[] photoBytes(int seed) {
        byte[] content = new byte[(int) ReviewSetup.BYTE_SIZE];
        for (int i = 0; i < content.length; i++) {
            content[i] = (byte) ((i * 31 + seed * 7 + (i >> 8)) & 0xFF);
        }
        return content;
    }

    /**
     * 등록 응답의 {@code uploadUrl}로 저장소에 직접 PUT하고(앱처럼 {@code uploadHeaders}를 붙인다) 저장소의 HTTP 상태를 돌려준다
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
        return send(request.build(), HttpResponse.BodyHandlers.discarding()).statusCode();
    }

    /** {@code POST /photos/{photoId}/uploaded}(본문 없음) → 202 */
    static JsonNode uploaded(TestUser user, String photoId) {
        return expectJson(
                user.api().post().uri("/photos/{photoId}/uploaded", photoId).exchange(), 202);
    }

    /** 받은 서명 주소로 저장소에 직접 GET한다(헤더 없이) */
    static HttpResponse<byte[]> download(String url) {
        return send(HttpRequest.newBuilder(URI.create(url)).GET().build(), HttpResponse.BodyHandlers.ofByteArray());
    }

    private static <T> HttpResponse<T> send(HttpRequest request, HttpResponse.BodyHandler<T> handler) {
        try {
            return HTTP.send(request, handler);
        } catch (IOException e) {
            throw new IllegalStateException("저장소에 닿지 못했다", e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        }
    }
}
