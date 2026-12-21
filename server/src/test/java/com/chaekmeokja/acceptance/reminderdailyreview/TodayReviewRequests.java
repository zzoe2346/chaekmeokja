package com.chaekmeokja.acceptance.reminderdailyreview;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.Map;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/** 서재의 오늘의 복습 테스트가 쓰는 요청. 모두 API 그대로다 */
final class TodayReviewRequests {

    static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    private TodayReviewRequests() {}

    /** {@code GET /library} 본문(200) */
    static JsonNode library(TestUser user) {
        return expectJson(user.api().get().uri("/library").exchange(), 200);
    }

    /** {@code GET /library}의 {@code todayReview}(null이면 JSON null 노드) */
    static JsonNode todayReview(TestUser user) {
        return library(user).get("todayReview");
    }

    /** {@code PATCH /highlights/{id}}로 글을 고친다(MY-05) */
    static void editHighlight(TestUser user, String highlightId, String editedText) {
        expectJson(
                user.api()
                        .patch()
                        .uri("/highlights/{highlightId}", highlightId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("editedText", editedText, "editMethod", "manual"))
                        .exchange(),
                200);
    }

    /** {@code DELETE /books/{id}}(LIB-05) */
    static void deleteBook(TestUser user, String bookId) {
        user.api()
                .delete()
                .uri("/books/{bookId}", bookId)
                .exchange()
                .expectStatus()
                .isEqualTo(204);
    }

    static Instant kst(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(SEOUL).toInstant();
    }
}
