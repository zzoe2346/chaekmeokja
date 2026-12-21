package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 세션 테스트의 준비와 확인에 쓰는 책·서재 요청.
 * booklibrary 패키지의 같은 이름 도우미는 package-private이라 필요한 만큼 따로 둔다.
 */
final class BookRequests {

    private BookRequests() {}

    /** {@code POST /books}로 책을 추가하고 그 ID(bk_…)를 돌려준다. 제목은 사용자마다 겹치지 않게 준다 */
    static String addId(TestUser user, String title) {
        RestTestClient.ResponseSpec response = user.api()
                .post()
                .uri("/books")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("title", title))
                .exchange();
        return expectJson(response, 201).get("id").asString();
    }

    /** {@code PATCH /books/{bookId}}로 다 읽음으로 바꾼다 */
    static void finish(TestUser user, String bookId) {
        RestTestClient.ResponseSpec response = user.api()
                .patch()
                .uri("/books/{bookId}", bookId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("status", "finished"))
                .exchange();
        expectJson(response, 200);
    }

    /** {@code GET /books/{bookId}} */
    static RestTestClient.ResponseSpec get(TestUser user, String bookId) {
        return user.api().get().uri("/books/{bookId}", bookId).exchange();
    }

    /** {@code GET /books} 첫 페이지 */
    static RestTestClient.ResponseSpec list(TestUser user) {
        return user.api().get().uri("/books").exchange();
    }

    /** {@code GET /library} */
    static RestTestClient.ResponseSpec library(TestUser user) {
        return user.api().get().uri("/library").exchange();
    }
}
