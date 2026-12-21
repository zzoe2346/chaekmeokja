package com.chaekmeokja.acceptance.highlightmysentences;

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
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 임베딩 작업 테스트(MY-04 V27~V30)의 준비: 되짚어 보기를 마치기 직전까지를 API로 만든다.
 * {@link MySentenceSetup}은 완료까지 한 번에 하고 {@code dismissed}를 하나만 만들어, 완료 전에 끼어들거나(트리거, 분석 중 사진)
 * {@code dismissed} 둘을 만들 수 없어 따로 둔다. 워커가 쓰는 페이지 문장만 {@link WorkerResults}로 쓴다.
 */
final class My04EmbedSetup {

    private My04EmbedSetup() {}

    /** 완료 직전의 세션: 끝난({@code reviewing}) 세션, 임시 저장을 마친 사진 */
    record Ready(String sessionId, String photoId) {}

    /**
     * 책을 넣고 세션을 시작해 사진 한 장을 등록하고 끝낸 뒤, {@code selected}를 페이지 문장 0번부터 써서 모두 고르고
     * {@code dismissed}는 형광펜 표시만 해 고르지 않은 채로 임시 저장한다(완료하면 {@code confirmed}·{@code dismissed}).
     */
    static Ready readyToComplete(
            TestUser user, WorkerResults worker, String title, List<String> selected, List<String> dismissed) {
        String sessionId = startSession(user, MySentenceSetup.addBook(user, title));
        String photoId = registerPhoto(user, sessionId, 1);
        endSession(user, sessionId);
        writeAndDraft(user, worker, sessionId, photoId, selected, dismissed);
        return new Ready(sessionId, photoId);
    }

    /** 이 사진에 문장을 쓰고({@code ready}) 임시 저장한다. 글의 뜻은 {@link #readyToComplete}와 같다 */
    static void writeAndDraft(
            TestUser user,
            WorkerResults worker,
            String sessionId,
            String photoId,
            List<String> selected,
            List<String> dismissed) {
        List<Sentence> sentences = new ArrayList<>();
        List<Map<String, Object>> selections = new ArrayList<>();
        for (int i = 0; i < selected.size(); i++) {
            sentences.add(new Sentence(i, selected.get(i), null, null, null, null));
            Map<String, Object> range = new LinkedHashMap<>();
            range.put("start", i);
            range.put("end", i);
            selections.add(range);
        }
        for (int j = 0; j < dismissed.size(); j++) {
            int idx = selected.size() + j;
            sentences.add(new Sentence(idx, dismissed.get(j), null, null, null, null)
                    .marked("highlighter", 100 + j, "opencv"));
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
    }

    /** 이 책으로 세션을 시작하고 ID(se_…)를 돌려준다 */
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

    /** 사진 한 장을 등록하고 ID(ph_…)를 돌려준다. 상태는 {@code registered} */
    static String registerPhoto(TestUser user, String sessionId, int shotOrder) {
        Map<String, Object> photo = new LinkedHashMap<>();
        photo.put("shotOrder", shotOrder);
        photo.put("pageNumber", MySentenceSetup.PAGE + shotOrder - 1);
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

    /** 세션을 끝낸다(사진이 있으면 {@code reviewing}) */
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

    /** {@code POST /sessions/{id}/review/complete}, 새 멱등 키로 */
    static RestTestClient.ResponseSpec complete(TestUser user, String sessionId) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/review/complete", sessionId)
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .exchange();
    }
}
