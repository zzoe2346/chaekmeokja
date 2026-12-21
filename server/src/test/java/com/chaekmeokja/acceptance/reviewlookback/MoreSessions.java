package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 같은 사용자의 두 번째 세션을 시작하는 준비. {@link ReviewSetup#startSession}은 늘 같은 제목으로 책을 넣어 같은 사용자가 두 번 부르면
 * {@code 409 BOOK_DUPLICATE}가 나므로, 이 제목의 책으로 세션을 시작한다.
 */
final class MoreSessions {

    private MoreSessions() {}

    /** 이 제목의 책을 넣고 그 책으로 세션을 시작해 세션 ID(se_…)를 돌려준다 */
    static String startSession(TestUser user, String bookTitle) {
        RestTestClient.ResponseSpec book = user.api()
                .post()
                .uri("/books")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("title", bookTitle))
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
}
