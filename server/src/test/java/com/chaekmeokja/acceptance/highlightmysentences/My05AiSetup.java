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

/**
 * AI로 고치기 테스트의 준비: 페이지 문장의 {@code idx}가 정해진 사진 한 장으로 되짚어 보기를 마친다
 * (AI로 고치기의 "맥락"은 같은 사진 페이지 문장의 {@code idx} 범위다). {@link MySentenceSetup}은 고르는 글을 0번부터 하나씩
 * 쓰므로 범위(예: 5~6)나 고르지 않은 앞뒤 문장을 둘 수 없어 따로 둔다. 책·세션·사진·끝내기·임시 저장·완료는 API로 하고, 워커가 쓰는 페이지
 * 문장만 {@link WorkerResults}로 쓴다. 표시·추천이 없는 문장이라 고르지 않은 문장은 {@code dismissed} 행이 되지 않는다.
 */
final class My05AiSetup {

    private My05AiSetup() {}

    /** 마친 세션과 그 사진 */
    record Done(String sessionId, String photoId) {}

    /** 고르는 범위({@code start}~{@code end}, 둘 다 포함) */
    record Range(int start, int end) {

        static Range of(int idx) {
            return new Range(idx, idx);
        }
    }

    /**
     * 이 책(bk_…)으로 세션을 시작해, 페이지 문장 {@code pageTexts}({@code idx} = 목록 순서)인 사진 한 장에서 {@code ranges}를 고르고
     * {@code manualTexts}를 직접 입력해 되짚어 보기를 마친다
     */
    static Done complete(
            TestUser user,
            WorkerResults worker,
            String bookId,
            List<String> pageTexts,
            List<Range> ranges,
            List<String> manualTexts) {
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
        photo.put("pageNumber", MySentenceSetup.PAGE);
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
        for (int idx = 0; idx < pageTexts.size(); idx++) {
            sentences.add(new Sentence(idx, pageTexts.get(idx), null, null, null, null));
        }
        worker.finish(photoId, "ready", sentences);

        List<Map<String, Object>> selections = new ArrayList<>();
        for (Range r : ranges) {
            Map<String, Object> range = new LinkedHashMap<>();
            range.put("start", r.start());
            range.put("end", r.end());
            selections.add(range);
        }
        Map<String, Object> draft = new LinkedHashMap<>();
        draft.put("selections", selections);
        draft.put("manualTexts", manualTexts);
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
        return new Done(sessionId, photoId);
    }

    /** 페이지 문장 {@code 0}~{@code count-1}, 글은 {@link WorkerResults#text(int)} */
    static List<String> numberedPage(int count) {
        List<String> texts = new ArrayList<>();
        for (int idx = 0; idx < count; idx++) {
            texts.add(WorkerResults.text(idx));
        }
        return texts;
    }
}
