package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 책 추가·삭제 요청(LIB-05). photocapture 패키지의 같은 이름 도우미는
 * package-private이라 필요한 만큼 따로 둔다.
 */
final class BookRequests {

    private BookRequests() {}

    /** {@code POST /books}로 책을 추가하고 그 ID(bk_…)를 돌려준다 */
    static String addId(TestUser user, String title) {
        RestTestClient.ResponseSpec response = user.api()
                .post()
                .uri("/books")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("title", title))
                .exchange();
        return expectJson(response, 201).get("id").asString();
    }

    /** 이 책(bk_…)으로 세션을 시작해 세션 ID(se_…)를 돌려준다 */
    static String startSession(TestUser user, String bookId) {
        RestTestClient.ResponseSpec response = user.api()
                .post()
                .uri("/sessions")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("bookId", bookId))
                .exchange();
        return expectJson(response, 201).get("id").asString();
    }

    /** {@code DELETE /books/{bookId}}(LIB-05) */
    static RestTestClient.ResponseSpec delete(TestUser user, String bookId) {
        return user.api().delete().uri("/books/{bookId}", bookId).exchange();
    }
}
