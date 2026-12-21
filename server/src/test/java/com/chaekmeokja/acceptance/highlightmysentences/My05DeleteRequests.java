package com.chaekmeokja.acceptance.highlightmysentences;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.List;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 문장 지우기와 그 결과를 보는 요청.
 */
final class My05DeleteRequests {

    private My05DeleteRequests() {}

    /** {@code DELETE /highlights/{highlightId}} */
    static RestTestClient.ResponseSpec delete(TestUser user, String highlightId) {
        return user.api().delete().uri("/highlights/{highlightId}", highlightId).exchange();
    }

    /** {@code GET /highlights/{highlightId}} */
    static RestTestClient.ResponseSpec detail(TestUser user, String highlightId) {
        return user.api().get().uri("/highlights/{highlightId}", highlightId).exchange();
    }

    /** {@code GET /highlights/{highlightId}/similar} */
    static RestTestClient.ResponseSpec similar(TestUser user, String highlightId) {
        return user.api()
                .get()
                .uri("/highlights/{highlightId}/similar", highlightId)
                .exchange();
    }

    /** {@code GET /library} */
    static RestTestClient.ResponseSpec library(TestUser user) {
        return user.api().get().uri("/library").exchange();
    }

    /** {@code GET /books} */
    static RestTestClient.ResponseSpec books(TestUser user) {
        return user.api().get().uri("/books").exchange();
    }

    /** {@code GET /books/{bookId}} */
    static RestTestClient.ResponseSpec book(TestUser user, String bookId) {
        return user.api().get().uri("/books/{bookId}", bookId).exchange();
    }

    /** 이 배열의 각 항목 {@code id}, 나온 순서대로 */
    static List<String> ids(JsonNode array) {
        List<String> ids = new ArrayList<>();
        array.forEach(item -> ids.add(item.get("id").asString()));
        return ids;
    }

    /** 이 배열에서 {@code id}가 이것인 항목. 없으면 준비가 틀린 것이다 */
    static JsonNode byId(JsonNode array, String id) {
        for (JsonNode item : array) {
            if (id.equals(item.get("id").asString())) {
                return item;
            }
        }
        throw new IllegalStateException("준비: 항목이 없다 " + id);
    }
}
