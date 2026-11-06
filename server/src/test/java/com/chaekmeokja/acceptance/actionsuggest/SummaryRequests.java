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
 * 완료 요약 요청(docs/work/2026-11-05-action-suggest/spec.md "GET /sessions/{sessionId}/summary", ACT-05·06)과 그 앞의 준비.
 * <p>
 * 준비는 API로 한다: 책·세션·사진 등록·끝내기·임시 저장·완료(docs/work/2026-11-05-review-look-back/spec.md). 워커가 쓰는 페이지
 * 문장만 {@link WorkerResults}로 쓴다. {@link SuggestSetup}은 사진이 한 장이라, 사진 여러 장 세션은 여기서 만든다.
 */
final class SummaryRequests {

	private SummaryRequests() {
	}

	// ---- 요청 ----

	/** {@code GET /sessions/{sessionId}/summary} */
	static RestTestClient.ResponseSpec summary(TestUser user, String sessionId) {
		return user.api().get().uri("/sessions/{sessionId}/summary", sessionId).exchange();
	}

	/** {@code GET /sessions/{sessionId}} */
	static RestTestClient.ResponseSpec session(TestUser user, String sessionId) {
		return user.api().get().uri("/sessions/{sessionId}", sessionId).exchange();
	}

	/** {@code PATCH /me/settings}, 이 본문으로(user-settings의 기존 API) */
	static RestTestClient.ResponseSpec patchSettings(TestUser user, Map<String, Object> body) {
		return user.api().patch().uri("/me/settings").contentType(MediaType.APPLICATION_JSON).body(body).exchange();
	}

	/** 요약 응답의 {@code actions[].id}, 나온 순서대로 */
	static List<String> actionIds(JsonNode body) {
		List<String> ids = new ArrayList<>();
		body.get("actions").forEach(a -> ids.add(a.get("id").asString()));
		return ids;
	}

	/** 요약 응답의 {@code actions[].content}, 나온 순서대로 */
	static List<String> actionContents(JsonNode body) {
		List<String> contents = new ArrayList<>();
		body.get("actions").forEach(a -> contents.add(a.get("content").asString()));
		return contents;
	}

	// ---- 준비 ----

	/** 사진 여러 장 세션. {@code photoIds}는 {@code shotOrder} 순 */
	record PhotoSession(String sessionId, List<String> photoIds) {
	}

	/** 이 제목의 책으로 세션을 시작해 사진을 {@code photos}장 등록한다. 세션은 열린 채다 */
	static PhotoSession openWithPhotos(TestUser user, String bookTitle, int photos) {
		String sessionId = SuggestSetup.startSession(user, bookTitle);
		List<String> photoIds = new ArrayList<>();
		for (int order = 1; order <= photos; order++) {
			Map<String, Object> photo = new LinkedHashMap<>();
			photo.put("shotOrder", order);
			photo.put("pageNumber", SuggestSetup.PAGE + order - 1);
			photo.put("contentType", "image/jpeg");
			photo.put("byteSize", 812345);
			photo.put("blurScore", 0.82);
			photo.put("replacesPhotoId", null);
			photo.put("clientOcr", null);
			photoIds.add(expectJson(user.api().post().uri("/sessions/{sessionId}/photos", sessionId)
				.header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
				.body(photo).exchange(), 201).get("photoId").asString());
		}
		return new PhotoSession(sessionId, photoIds);
	}

	/** {@code POST /sessions/{sessionId}/end}, {@code endedAt} 없이(서버 지금으로 끝남) */
	static void end(TestUser user, String sessionId) {
		expectJson(user.api().post().uri("/sessions/{sessionId}/end", sessionId)
			.contentType(MediaType.APPLICATION_JSON).body(Map.of()).exchange(), 200);
	}

	/**
	 * 이 사진(ph_…)에 이 글들을 표시 없는 페이지 문장으로 쓰고({@code ready}), {@code selected}가 있으면 그 문장들을 한 문장 범위로 골라
	 * 임시 저장한다. {@code selected}가 비면 임시 저장하지 않는다(표시·추천이 없으니 확정 문장도 거절 문장도 생기지 않는다).
	 */
	static void writeAndSelect(TestUser user, WorkerResults worker, String sessionId, String photoId,
			List<String> texts, int... selected) {
		List<Sentence> sentences = new ArrayList<>();
		for (int i = 0; i < texts.size(); i++) {
			sentences.add(new Sentence(i, texts.get(i), null, null, null, null));
		}
		worker.finish(photoId, "ready", sentences);
		if (selected.length == 0) {
			return;
		}
		List<Map<String, Object>> selections = new ArrayList<>();
		for (int idx : selected) {
			Map<String, Object> range = new LinkedHashMap<>();
			range.put("start", idx);
			range.put("end", idx);
			selections.add(range);
		}
		Map<String, Object> draft = new LinkedHashMap<>();
		draft.put("selections", selections);
		draft.put("manualTexts", List.of());
		draft.put("skipped", false);
		expectJson(user.api().put().uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
			.contentType(MediaType.APPLICATION_JSON).body(draft).exchange(), 200);
	}

	/** 이 제목의 책으로 세션을 시작해 사진 없이 끝낸 세션({@code done}). 세션 ID를 돌려준다 */
	static String endedWithoutPhotos(TestUser user, String bookTitle) {
		String sessionId = SuggestSetup.startSession(user, bookTitle);
		end(user, sessionId);
		return sessionId;
	}

}
