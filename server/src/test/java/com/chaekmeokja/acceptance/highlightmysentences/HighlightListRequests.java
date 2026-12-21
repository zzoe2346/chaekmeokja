package com.chaekmeokja.acceptance.highlightmysentences;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.test.web.servlet.client.RestTestClient;
import org.springframework.web.util.UriBuilder;
import tools.jackson.databind.JsonNode;

/**
 * 내 문장 목록 요청.
 * 쿼리 값은 URI 템플릿 값으로 넘겨 {@code %}·{@code _}·공백·한글이 글자 그대로 서버에 가게 인코딩한다.
 */
final class HighlightListRequests {

    private HighlightListRequests() {}

    /** 쿼리 없는 {@code GET /highlights} */
    static RestTestClient.ResponseSpec list(TestUser user) {
        return list(user, Map.of());
    }

    /** {@code GET /highlights?<이름>=<값>…}. 값은 인코딩해 붙인다 */
    static RestTestClient.ResponseSpec list(TestUser user, Map<String, String> query) {
        Map<String, String> params = new LinkedHashMap<>(query);
        return user.api()
                .get()
                .uri(b -> {
                    UriBuilder builder = b.path("/highlights");
                    for (String name : params.keySet()) {
                        builder = builder.queryParam(name, "{" + name + "}");
                    }
                    return builder.build(params);
                })
                .exchange();
    }

    /** {@code ?q=…} 하나 */
    static RestTestClient.ResponseSpec search(TestUser user, String q) {
        return list(user, Map.of("q", q));
    }

    /** 응답의 {@code items[].id}, 나온 순서대로 */
    static List<String> itemIds(JsonNode body) {
        List<String> ids = new ArrayList<>();
        body.get("items").forEach(item -> ids.add(item.get("id").asString()));
        return ids;
    }

    /** 응답의 {@code items[].text}, 나온 순서대로 */
    static List<String> itemTexts(JsonNode body) {
        List<String> texts = new ArrayList<>();
        body.get("items").forEach(item -> texts.add(item.get("text").asString()));
        return texts;
    }

    /** 응답의 {@code nextCursor}. JSON null이거나 없으면 null */
    static String nextCursor(JsonNode body) {
        JsonNode cursor = body.get("nextCursor");
        return cursor == null || cursor.isNull() ? null : cursor.asString();
    }
}
