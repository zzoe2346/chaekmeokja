package com.chaekmeokja.acceptance.booklibrary;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.HashMap;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 서재와 책 인수 테스트가 함께 쓰는 요청.
 */
final class BookRequests {

    private BookRequests() {}

    /** {@code POST /books}. author가 {@code null}이면 칸을 보내지 않는다 */
    static RestTestClient.ResponseSpec add(TestUser user, String title, String author) {
        Map<String, Object> body = new HashMap<>();
        body.put("title", title);
        if (author != null) {
            body.put("author", author);
        }
        return add(user, body);
    }

    static RestTestClient.ResponseSpec add(TestUser user, Map<String, Object> body) {
        return user.api()
                .post()
                .uri("/books")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 책을 추가하고 그 ID(bk_…)를 돌려준다 */
    static String addId(TestUser user, String title, String author) {
        return expectJson(add(user, title, author), 201).get("id").asString();
    }

    /** {@code GET /books?…}. 쿼리는 그대로 붙인다(예: {@code "status=reading&limit=20"}, 없으면 {@code ""}) */
    static RestTestClient.ResponseSpec list(TestUser user, String query) {
        return user.api()
                .get()
                .uri("/books" + (query.isEmpty() ? "" : "?" + query))
                .exchange();
    }

    /** {@code PATCH /books/{bookId}} */
    static RestTestClient.ResponseSpec patch(TestUser user, String bookId, Map<String, Object> body) {
        return user.api()
                .patch()
                .uri("/books/{bookId}", bookId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 다 읽음으로 바꾼다(LIB-05). 목록·서재 테스트의 준비에 쓴다 */
    static void finish(TestUser user, String bookId) {
        expectJson(patch(user, bookId, Map.of("status", "finished")), 200);
    }

    /** {@code DELETE /books/{bookId}} */
    static RestTestClient.ResponseSpec delete(TestUser user, String bookId) {
        return user.api().delete().uri("/books/{bookId}", bookId).exchange();
    }

    static RestTestClient.ResponseSpec get(TestUser user, String bookId) {
        return user.api().get().uri("/books/{bookId}", bookId).exchange();
    }
}
