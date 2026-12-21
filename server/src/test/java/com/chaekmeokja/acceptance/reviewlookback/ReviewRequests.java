package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.util.ArrayList;
import java.util.List;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 되짚어 보기 요청.
 */
final class ReviewRequests {

    private ReviewRequests() {}

    /** {@code GET /sessions/{sessionId}/review} */
    static RestTestClient.ResponseSpec get(TestUser user, String sessionId) {
        return user.api().get().uri("/sessions/{sessionId}/review", sessionId).exchange();
    }

    /** {@code GET /sessions/{sessionId}/review}의 본문(200) */
    static JsonNode review(TestUser user, String sessionId) {
        return expectJson(get(user, sessionId), 200);
    }

    /** 조회 본문의 {@code photos}에서 이 사진(ph_…). 없으면 실패 */
    static JsonNode photo(JsonNode review, String photoId) {
        for (JsonNode photo : review.get("photos")) {
            if (photo.get("photoId").asString().equals(photoId)) {
                return photo;
            }
        }
        throw new AssertionError("조회에 사진이 없다: " + photoId);
    }

    /** 조회 본문의 {@code photos}에 나온 사진 ID들, 나온 순서대로 */
    static List<String> photoIds(JsonNode review) {
        List<String> ids = new ArrayList<>();
        review.get("photos").forEach(p -> ids.add(p.get("photoId").asString()));
        return ids;
    }
}
