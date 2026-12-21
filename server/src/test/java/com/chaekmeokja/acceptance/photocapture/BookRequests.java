package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 사진 테스트의 준비에 쓰는 책 요청.
 * 다른 패키지의 같은 이름 도우미는 package-private이라 필요한 만큼 따로 둔다.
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

    /** {@code DELETE /books/{bookId}}(LIB-05) */
    static RestTestClient.ResponseSpec delete(TestUser user, String bookId) {
        return user.api().delete().uri("/books/{bookId}", bookId).exchange();
    }
}
