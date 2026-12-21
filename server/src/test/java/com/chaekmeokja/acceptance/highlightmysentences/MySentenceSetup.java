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
 * 내 문장 테스트의 준비: 책을 넣고, 그 책으로 세션을 시작해 사진 한 장을 등록하고 끝낸 뒤, 문장을 골라 되짚어 보기를 마친다. 책·세션·사진·끝내기·임시 저장·완료는 API로 하고,
 * 워커가 쓰는 페이지 문장만 {@link WorkerResults}로 쓴다. 다른 패키지의 같은 도우미는 package-private이라 따로 둔다.
 */
final class MySentenceSetup {

    /** 사진의 기본 쪽수 */
    static final int PAGE = 158;

    private MySentenceSetup() {}

    /**
     * 사진 한 장의 내용.
     *
     * @param pageNumber 사진 쪽수. null이면 등록할 때 보내지 않는다
     * @param selected 페이지 문장 0번부터 차례로 쓰고 하나씩 골라 {@code confirmed}가 되는 글
     * @param highlighter 고르는 문장마다 형광펜 표시(묶음 하나씩)를 붙일지
     * @param manualTexts 직접 입력({@code manualTexts}), {@code confirmed}·{@code manual}이 된다
     * @param dismissedText null이 아니면 형광펜 표시만 하고 고르지 않아 {@code dismissed}가 되는 문장의 글
     */
    record Page(
            Integer pageNumber,
            List<String> selected,
            boolean highlighter,
            List<String> manualTexts,
            String dismissedText) {

        /** 쪽수 {@link #PAGE}, 이 글들을 표시 없이 고른다 */
        static Page of(String... texts) {
            return new Page(PAGE, List.of(texts), false, List.of(), null);
        }

        /** 이 글들을 표시 없이 고른다 */
        static Page of(List<String> texts) {
            return new Page(PAGE, List.copyOf(texts), false, List.of(), null);
        }

        Page highlighted() {
            return new Page(pageNumber, selected, true, manualTexts, dismissedText);
        }

        Page withoutPageNumber() {
            return new Page(null, selected, highlighter, manualTexts, dismissedText);
        }

        Page withManual(String... texts) {
            return new Page(pageNumber, selected, highlighter, List.of(texts), dismissedText);
        }

        Page withDismissed(String text) {
            return new Page(pageNumber, selected, highlighter, manualTexts, text);
        }
    }

    /** 마친 세션과 그 사진 */
    record Completed(String sessionId, String photoId) {}

    /** {@code POST /books}로 책을 넣고 ID(bk_…)를 돌려준다 */
    static String addBook(TestUser user, String title) {
        return addBook(user, title, null);
    }

    /** {@code POST /books}로 이 제목·저자의 책을 넣고 ID(bk_…)를 돌려준다. 저자가 null이면 보내지 않는다 */
    static String addBook(TestUser user, String title, String author) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("title", title);
        if (author != null) {
            body.put("author", author);
        }
        return expectJson(
                        user.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(body)
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }

    /** 이 책으로 세션을 시작해 사진 한 장에 이 내용을 남기고 되짚어 보기를 마친다 */
    static Completed complete(TestUser user, WorkerResults worker, String bookId, Page page) {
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
        if (page.pageNumber() != null) {
            photo.put("pageNumber", page.pageNumber());
        }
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
        for (int i = 0; i < page.selected().size(); i++) {
            Sentence s = new Sentence(i, page.selected().get(i), null, null, null, null);
            sentences.add(page.highlighter() ? s.marked("highlighter", i + 1, "opencv") : s);
            Map<String, Object> range = new LinkedHashMap<>();
            range.put("start", i);
            range.put("end", i);
            selections.add(range);
        }
        if (page.dismissedText() != null) {
            int idx = page.selected().size();
            sentences.add(new Sentence(idx, page.dismissedText(), null, null, null, null)
                    .marked("highlighter", 10_000, "opencv"));
        }
        worker.finish(photoId, "ready", sentences);

        Map<String, Object> draft = new LinkedHashMap<>();
        draft.put("selections", selections);
        draft.put("manualTexts", page.manualTexts());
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
        return new Completed(sessionId, photoId);
    }
}
