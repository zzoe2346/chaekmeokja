package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 서랍(책 없는 세션) 테스트의 요청. 다른 패키지의 같은 도우미는 package-private이라 필요한 만큼 따로 둔다.
 */
final class DrawerRequests {

    private DrawerRequests() {}

    /** {@code POST /books} {@code { "title": … }}로 책을 넣고 그 ID(bk_…) */
    static String addBook(TestUser user, String title) {
        return expectJson(
                        user.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("title", title))
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }

    /** {@code POST /sessions}를 이 본문으로 */
    static RestTestClient.ResponseSpec start(TestUser user, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/sessions")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 책 없이({@code {}}) 세션을 만들고 그 ID(se_…) */
    static String startWithoutBook(TestUser user) {
        return expectJson(start(user, Map.of()), 201).get("id").asString();
    }

    /** 이 책으로 세션을 시작하고 그 ID(se_…) */
    static String startWithBook(TestUser user, String bookId) {
        return expectJson(start(user, Map.of("bookId", bookId)), 201).get("id").asString();
    }

    /** {@code GET /sessions/{sessionId}} */
    static RestTestClient.ResponseSpec get(RestTestClient client, String sessionId) {
        return client.get().uri("/sessions/{sessionId}", sessionId).exchange();
    }

    /** {@code POST /sessions/{sessionId}/end}({@code {}}) */
    static RestTestClient.ResponseSpec end(TestUser user, String sessionId) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/end", sessionId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of())
                .exchange();
    }

    /** {@code PATCH /sessions/{sessionId}/book}를 이 본문으로 */
    static RestTestClient.ResponseSpec chooseBook(RestTestClient client, String sessionId, Map<String, Object> body) {
        return client.patch()
                .uri("/sessions/{sessionId}/book", sessionId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** {@code PATCH /sessions/{sessionId}/book} {@code { "bookId": … }} */
    static RestTestClient.ResponseSpec chooseBook(TestUser user, String sessionId, String bookId) {
        return chooseBook(user.api(), sessionId, Map.of("bookId", bookId));
    }

    /** {@code GET /drawer} */
    static RestTestClient.ResponseSpec drawer(RestTestClient client) {
        return client.get().uri("/drawer").exchange();
    }

    /** {@code POST /sessions/{sessionId}/cancel} */
    static RestTestClient.ResponseSpec cancel(RestTestClient client, String sessionId) {
        return client.post().uri("/sessions/{sessionId}/cancel", sessionId).exchange();
    }

    /** {@code POST /sessions/{sessionId}/photos}를 새 {@code Idempotency-Key}로 등록하고 사진 ID(ph_…) */
    static String registerPhoto(TestUser user, String sessionId, int shotOrder) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", 812345);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", null);
        body.put("clientOcr", null);
        return expectJson(
                        user.api()
                                .post()
                                .uri("/sessions/{sessionId}/photos", sessionId)
                                .header("Idempotency-Key", UUID.randomUUID().toString())
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(body)
                                .exchange(),
                        201)
                .get("photoId")
                .asString();
    }

    /** {@code GET /library} */
    static RestTestClient.ResponseSpec library(TestUser user) {
        return user.api().get().uri("/library").exchange();
    }

    /** {@code GET /books/{bookId}} */
    static RestTestClient.ResponseSpec book(TestUser user, String bookId) {
        return user.api().get().uri("/books/{bookId}", bookId).exchange();
    }

    /** {@code GET /stats/monthly}(이번 달) */
    static RestTestClient.ResponseSpec stats(TestUser user) {
        return user.api().get().uri("/stats/monthly").exchange();
    }

    /** {@code GET /sessions/{sessionId}/summary} */
    static RestTestClient.ResponseSpec summary(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}/summary", sessionId).exchange();
    }

    /** {@code GET /sessions/{sessionId}/review} */
    static RestTestClient.ResponseSpec review(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}/review", sessionId).exchange();
    }

    /** {@code PUT /sessions/{sessionId}/review/photos/{photoId}}: 이 범위 {@code [start, end]}만 고른 본문 */
    static RestTestClient.ResponseSpec draft(TestUser user, String sessionId, String photoId, int start, int end) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("selections", List.of(Map.of("start", start, "end", end)));
        body.put("manualTexts", List.of());
        body.put("skipped", false);
        return user.api()
                .put()
                .uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** {@code POST /sessions/{sessionId}/review/complete}를 새 {@code Idempotency-Key}로 */
    static RestTestClient.ResponseSpec complete(TestUser user, String sessionId) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/review/complete", sessionId)
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .exchange();
    }
}
