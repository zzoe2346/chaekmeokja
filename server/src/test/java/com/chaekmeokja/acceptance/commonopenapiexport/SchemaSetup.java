package com.chaekmeokja.acceptance.commonopenapiexport;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import com.chaekmeokja.acceptance.support.WorkerResults.Sentence;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 대표 응답 스키마 검증의 준비 요청.
 * 책·세션·사진·끝내기·임시 저장·완료는 API로 하고,
 * 워커가 쓰는 페이지 문장만 {@link WorkerResults}로 쓴다.
 * 워커(OCR·표시 판별)는 서버 밖에 있어 API로 만들 수 없기 때문이다. 다른 패키지의 같은 도우미는 package-private이라 따로 둔다.
 */
final class SchemaSetup {

    /** 사진의 쪽수 */
    static final int PAGE = 158;

    private SchemaSetup() {}

    /** 되짚어 보기를 마친 세션과 확정된 문장 ID(hl_…), 고른 순서대로 */
    record Completed(String sessionId, List<String> highlightIds) {}

    /** {@code POST /books}로 이 제목의 책을 넣고 ID(bk_…)를 돌려준다 */
    static String addBook(TestUser user, String title) {
        return expectJson(
                        user.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("title", title))
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }

    /** 이 책으로 세션을 시작해 세션 ID(se_…)를 돌려준다 */
    static String startSession(TestUser user, String bookId) {
        return expectJson(
                        user.api()
                                .post()
                                .uri("/sessions")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("bookId", bookId))
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }

    /** 이 세션에 사진 한 장({@code shotOrder} 1, 쪽수 {@link #PAGE})을 등록하고 사진 ID(ph_…)를 돌려준다 */
    static String registerPhoto(TestUser user, String sessionId) {
        Map<String, Object> photo = new LinkedHashMap<>();
        photo.put("shotOrder", 1);
        photo.put("pageNumber", PAGE);
        photo.put("contentType", "image/jpeg");
        photo.put("byteSize", 812345);
        photo.put("blurScore", 0.82);
        photo.put("replacesPhotoId", null);
        photo.put("clientOcr", null);
        return expectJson(
                        user.api()
                                .post()
                                .uri("/sessions/{sessionId}/photos", sessionId)
                                .header("Idempotency-Key", UUID.randomUUID().toString())
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(photo)
                                .exchange(),
                        201)
                .get("photoId")
                .asString();
    }

    /** {@code POST /sessions/{sessionId}/end}({@code {}}). 사진이 있으면 세션은 {@code reviewing}이 된다 */
    static void endSession(TestUser user, String sessionId) {
        expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange(),
                200);
    }

    /**
     * 이 책으로 세션을 시작해 사진 한 장을 등록하고 끝낸 뒤, 이 글들을 표시 없는 페이지 문장으로 쓰고 하나씩 골라 되짚어 보기를 마친다.
     * 글마다 {@code confirmed} 문장이 하나씩 생긴다.
     */
    static Completed complete(TestUser user, WorkerResults worker, String bookId, List<String> texts) {
        String sessionId = startSession(user, bookId);
        String photoId = registerPhoto(user, sessionId);
        endSession(user, sessionId);

        List<Sentence> sentences = new ArrayList<>();
        List<Map<String, Object>> selections = new ArrayList<>();
        for (int i = 0; i < texts.size(); i++) {
            sentences.add(new Sentence(i, texts.get(i), null, null, null, null));
            Map<String, Object> range = new LinkedHashMap<>();
            range.put("start", i);
            range.put("end", i);
            selections.add(range);
        }
        worker.finish(photoId, "ready", sentences);

        Map<String, Object> draft = new LinkedHashMap<>();
        draft.put("selections", selections);
        draft.put("manualTexts", List.of());
        draft.put("skipped", false);
        expectJson(
                user.api()
                        .put()
                        .uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(draft)
                        .exchange(),
                200);

        JsonNode done = expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/review/complete", sessionId)
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .exchange(),
                200);
        List<String> ids = new ArrayList<>();
        done.get("highlightIds").forEach(id -> ids.add(id.asString()));
        if (ids.size() != texts.size()) {
            throw new IllegalStateException("준비: 확정 문장 수가 다르다 " + ids.size() + "/" + texts.size());
        }
        return new Completed(sessionId, ids);
    }

    /** {@code DELETE /highlights/{highlightId}} → 204 */
    static void deleteHighlight(TestUser user, String highlightId) {
        user.api()
                .delete()
                .uri("/highlights/{highlightId}", highlightId)
                .exchange()
                .expectStatus()
                .isEqualTo(204);
    }

    /** {@code GET /library}의 200 본문 */
    static JsonNode library(TestUser user) {
        return expectJson(user.api().get().uri("/library").exchange(), 200);
    }

    /** {@code GET /books/{bookId}}의 200 본문 */
    static JsonNode book(TestUser user, String bookId) {
        return expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
    }

    /** {@code GET /sessions/{sessionId}/review}의 200 본문 */
    static JsonNode review(TestUser user, String sessionId) {
        return expectJson(
                user.api().get().uri("/sessions/{sessionId}/review", sessionId).exchange(), 200);
    }
}
