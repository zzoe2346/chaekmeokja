package com.chaekmeokja.acceptance.reminderdailyreview;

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

/**
 * 오늘의 복습 테스트의 준비: 책을 넣고, 세션 하나에 사진 한 장을 남겨 되짚어 보기를 마쳐 문장을 만든다. 책·세션·사진·끝내기·임시 저장·완료는 API로 하고,
 * 워커가 쓰는 페이지 문장만 {@link WorkerResults}로 쓴다. 다른 패키지의 같은 도우미는 package-private이라 따로 둔다.
 * <p>
 * 문장의 {@code created_at}은 완료할 때의 서버 시계다. 그래서 날짜별 문장(11/1, 11/2 …)은 테스트가 시계를 그날로 옮긴 뒤 이것을 부른다.
 */
final class ReminderSetup {

    private ReminderSetup() {}

    /** {@code POST /books}로 책을 넣고 ID(bk_…)를 돌려준다 */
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

    /** 이 글들을 {@code confirmed} 문장으로 남긴다. 마친 세션의 ID(se_…)를 돌려준다 */
    static String leave(TestUser user, WorkerResults worker, String bookId, String... texts) {
        return leave(user, worker, bookId, List.of(texts), null);
    }

    /**
     * 세션을 시작해 사진 한 장을 등록하고 끝낸 뒤 되짚어 보기를 마친다. 마친 세션의 ID(se_…)를 돌려준다.
     *
     * @param selected 페이지 문장 0번부터 차례로 쓰고 하나씩 골라 {@code confirmed}가 되는 글
     * @param dismissedText null이 아니면 형광펜 표시만 하고 고르지 않아 {@code dismissed}가 되는 문장의 글
     */
    static String leave(
            TestUser user, WorkerResults worker, String bookId, List<String> selected, String dismissedText) {
        String sessionId = expectJson(
                        user.api()
                                .post()
                                .uri("/sessions")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("bookId", bookId))
                                .exchange(),
                        201)
                .get("id")
                .asString();

        Map<String, Object> photo = new LinkedHashMap<>();
        photo.put("shotOrder", 1);
        photo.put("pageNumber", 132);
        photo.put("contentType", "image/jpeg");
        photo.put("byteSize", 812345);
        photo.put("blurScore", 0.82);
        photo.put("replacesPhotoId", null);
        photo.put("clientOcr", null);
        String photoId = expectJson(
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
        expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange(),
                200);

        List<Sentence> sentences = new ArrayList<>();
        List<Map<String, Object>> selections = new ArrayList<>();
        for (int i = 0; i < selected.size(); i++) {
            sentences.add(new Sentence(i, selected.get(i), null, null, null, null));
            Map<String, Object> range = new LinkedHashMap<>();
            range.put("start", i);
            range.put("end", i);
            selections.add(range);
        }
        if (dismissedText != null) {
            sentences.add(new Sentence(selected.size(), dismissedText, null, null, null, null)
                    .marked("highlighter", 10_000, "opencv"));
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

        expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/review/complete", sessionId)
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .exchange(),
                200);
        return sessionId;
    }

    /** {@code PATCH /me/settings}로 설정을 바꾼다 */
    static void settings(TestUser user, Map<String, Object> body) {
        expectJson(
                user.api()
                        .patch()
                        .uri("/me/settings")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(body)
                        .exchange(),
                200);
    }

    /** 시작 설정: 알림 켬, {@code 21:00}, {@code Asia/Seoul} */
    static void startSettings(TestUser user) {
        settings(user, Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "Asia/Seoul"));
    }

    /** {@code DELETE /highlights/{id}}로 문장을 지운다(MY-05) */
    static void deleteHighlight(TestUser user, String highlightId) {
        user.api()
                .delete()
                .uri("/highlights/{highlightId}", highlightId)
                .exchange()
                .expectStatus()
                .isEqualTo(204);
    }
}
