package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import com.chaekmeokja.acceptance.support.WorkerResults.Sentence;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 해보기 제안 테스트의 준비: 되짚어 보기를 마친 세션(docs/work/2026-11-05-action-suggest/spec.md "Verify" 머리말).
 * 책·세션·사진·끝내기·임시 저장·완료는 API로 하고(docs/work/2026-11-05-review-look-back/spec.md), 워커가 쓰는 페이지 문장만
 * {@link WorkerResults}로 쓴다. 다른 패키지의 같은 도우미는 package-private이라 필요한 만큼 따로 둔다.
 * <p>
 * 사진은 한 장(쪽수 {@link #PAGE})이고, 문장 글을 정해 표시 없는 페이지 문장으로 쓴 뒤 문장마다 한 문장 범위로 골라 마친다.
 * 그래서 {@code confirmed} 문장의 글은 정한 글 그대로이고, 순서도 정한 순서다({@code highlightIds}는 {@code start} 순).
 */
final class SuggestSetup {

	/** 사진의 쪽수 */
	static final int PAGE = 158;

	private SuggestSetup() {
	}

	/**
	 * 되짚어 보기를 마친 세션.
	 *
	 * @param highlightIds 완료 응답의 {@code highlightIds}(hl_…), 순서대로
	 * @param texts 그 문장들의 글, 같은 순서
	 */
	record Completed(String sessionId, String bookTitle, List<String> highlightIds, List<String> texts) {
	}

	/** "표준 세션": {@code confirmed} 문장 4개(hl1~hl4)가 있고 되짚어 보기를 마친 세션. 글은 {@link #texts(String, int)} */
	static Completed standard(TestUser user, WorkerResults worker, String bookTitle) {
		return completed(user, worker, bookTitle, texts(bookTitle, 4));
	}

	/** 이 글들이 순서대로 {@code confirmed} 문장인 마친 세션 */
	static Completed completed(TestUser user, WorkerResults worker, String bookTitle, List<String> texts) {
		Reviewing r = reviewing(user, worker, bookTitle, texts);
		JsonNode done = complete(user, r.sessionId());
		List<String> ids = new ArrayList<>();
		done.get("highlightIds").forEach(id -> ids.add(id.asString()));
		if (ids.size() != texts.size()) {
			throw new IllegalStateException("준비: 확정 문장 수가 다르다 " + ids.size() + "/" + texts.size());
		}
		return new Completed(r.sessionId(), bookTitle, ids, texts);
	}

	/** 세션과 그 세션의 사진 한 장 */
	record Reviewing(String sessionId, String photoId) {
	}

	/** 이 글들을 페이지 문장으로 쓰고 모두 골라 임시 저장까지 한 {@code reviewing} 세션(아직 마치지 않음) */
	static Reviewing reviewing(TestUser user, WorkerResults worker, String bookTitle, List<String> texts) {
		Reviewing r = endedWithPhoto(user, bookTitle);
		List<Sentence> sentences = new ArrayList<>();
		List<Map<String, Object>> selections = new ArrayList<>();
		for (int i = 0; i < texts.size(); i++) {
			sentences.add(new Sentence(i, texts.get(i), null, null, null, null));
			selections.add(range(i, i));
		}
		worker.finish(r.photoId(), "ready", sentences);
		putDraft(user, r, selections, false);
		return r;
	}

	/**
	 * 표준 사진({@link WorkerResults#standardSentences()}, 표시 묶음과 추천이 있다)으로 마친 세션. {@code selected}가 비면
	 * 건너뛰기로 마쳐 {@code dismissed} 문장만 남고, 아니면 그 문장들을 한 문장 범위로 골라 마친다.
	 */
	static String completedOnStandardPhoto(TestUser user, WorkerResults worker, String bookTitle, int... selected) {
		Reviewing r = endedWithPhoto(user, bookTitle);
		worker.standardPhoto(r.photoId());
		List<Map<String, Object>> selections = new ArrayList<>();
		for (int idx : selected) {
			selections.add(range(idx, idx));
		}
		putDraft(user, r, selections, selected.length == 0);
		complete(user, r.sessionId());
		return r.sessionId();
	}

	/** {@code "<책 제목>의 n번째 문장입니다."}, n = 1…count */
	static List<String> texts(String bookTitle, int count) {
		List<String> texts = new ArrayList<>();
		for (int n = 1; n <= count; n++) {
			texts.add(bookTitle + "의 " + n + "번째 문장입니다.");
		}
		return texts;
	}

	/** 이 제목의 책을 넣고 그 책으로 세션을 시작해 세션 ID(se_…)를 돌려준다. 세션은 열린 채다 */
	static String startSession(TestUser user, String bookTitle) {
		RestTestClient.ResponseSpec book = user.api().post().uri("/books").contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("title", bookTitle)).exchange();
		String bookId = expectJson(book, 201).get("id").asString();
		RestTestClient.ResponseSpec session = user.api().post().uri("/sessions")
			.contentType(MediaType.APPLICATION_JSON).body(Map.of("bookId", bookId)).exchange();
		return expectJson(session, 201).get("id").asString();
	}

	/** {@code POST /sessions/{id}/review/complete}(새 {@code Idempotency-Key})의 200 본문 */
	static JsonNode complete(TestUser user, String sessionId) {
		return expectJson(user.api().post().uri("/sessions/{sessionId}/review/complete", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString()).exchange(), 200);
	}

	private static Reviewing endedWithPhoto(TestUser user, String bookTitle) {
		String sessionId = startSession(user, bookTitle);
		Map<String, Object> photo = new LinkedHashMap<>();
		photo.put("shotOrder", 1);
		photo.put("pageNumber", PAGE);
		photo.put("contentType", "image/jpeg");
		photo.put("byteSize", 812345);
		photo.put("blurScore", 0.82);
		photo.put("replacesPhotoId", null);
		photo.put("clientOcr", null);
		String photoId = expectJson(user.api().post().uri("/sessions/{sessionId}/photos", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
			.body(photo).exchange(), 201).get("photoId").asString();
		expectJson(user.api().post().uri("/sessions/{sessionId}/end", sessionId)
			.contentType(MediaType.APPLICATION_JSON).body(Map.of()).exchange(), 200);
		return new Reviewing(sessionId, photoId);
	}

	private static void putDraft(TestUser user, Reviewing r, List<Map<String, Object>> selections, boolean skipped) {
		Map<String, Object> body = new LinkedHashMap<>();
		body.put("selections", selections);
		body.put("manualTexts", List.of());
		body.put("skipped", skipped);
		expectJson(user.api().put().uri("/sessions/{sessionId}/review/photos/{photoId}", r.sessionId(), r.photoId())
			.contentType(MediaType.APPLICATION_JSON).body(body).exchange(), 200);
	}

	private static Map<String, Object> range(int start, int end) {
		Map<String, Object> range = new LinkedHashMap<>();
		range.put("start", start);
		range.put("end", end);
		return range;
	}

}
