package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 사진 테스트의 준비와 확인에 쓰는 세션 요청.
 * sessionreading 패키지의 같은 이름 도우미는 package-private이라 필요한 만큼 따로 둔다.
 */
final class SessionRequests {

    private SessionRequests() {}

    /** 책을 하나 넣고 그 책으로 세션을 시작해 세션 ID(se_…)를 돌려준다 */
    static String startWithNewBook(TestUser user) {
        String bookId = BookRequests.addId(user, "사진 찍을 책");
        RestTestClient.ResponseSpec response = user.api()
                .post()
                .uri("/sessions")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("bookId", bookId))
                .exchange();
        return expectJson(response, 201).get("id").asString();
    }

    /** 주어진 제목의 책을 하나 넣고 그 책으로 세션을 시작해 세션 ID(se_…)를 돌려준다. 같은 사용자가 세션을 둘 이상 열 때 */
    static String startWithNewBook(TestUser user, String bookTitle) {
        String bookId = BookRequests.addId(user, bookTitle);
        RestTestClient.ResponseSpec response = user.api()
                .post()
                .uri("/sessions")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("bookId", bookId))
                .exchange();
        return expectJson(response, 201).get("id").asString();
    }

    /** {@code GET /sessions/{sessionId}} */
    static RestTestClient.ResponseSpec get(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}", sessionId).exchange();
    }

    /** 세션의 {@code photoCount} */
    static int photoCount(TestUser user, String sessionId) {
        return expectJson(get(user, sessionId), 200).get("photoCount").asInt();
    }

    /** {@code POST /sessions/{sessionId}/end}를 {@code endedAt} 없이({@code {}}) */
    static RestTestClient.ResponseSpec end(TestUser user, String sessionId) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/end", sessionId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of())
                .exchange();
    }

    /** 이 책(bk_…)으로 세션을 시작해 세션 ID(se_…)를 돌려준다. 책 ID가 따로 필요할 때(책 지우기) */
    static String startId(TestUser user, String bookId) {
        RestTestClient.ResponseSpec response = user.api()
                .post()
                .uri("/sessions")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("bookId", bookId))
                .exchange();
        return expectJson(response, 201).get("id").asString();
    }
}
