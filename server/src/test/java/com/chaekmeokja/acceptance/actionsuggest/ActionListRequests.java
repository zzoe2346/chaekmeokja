package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.FakeActionSuggester;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import com.chaekmeokja.acceptance.support.WorkerResults.Sentence;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 저장한 해보기의 목록·상세·고치기 요청(docs/work/2026-11-05-action-suggest/spec.md "GET /actions · GET /actions/{actionId}",
 * "PATCH /actions/{actionId}"), 책 상세({@code GET /books/{bookId}}의 {@code actionCount}), 그리고 그 앞의 준비.
 * <p>
 * 준비는 한 책에 여러 세션을 쌓아야 한다(책별 {@code counts}·{@code actionCount}). {@link SuggestSetup}은 세션마다 새 책을 만들므로,
 * 여기서는 정한 책({@code bookId})으로 세션을 시작해 같은 방식(사진 한 장, 표시 없는 페이지 문장, 모두 골라 마침)으로 되짚어 보기를
 * 마친다. 그다음 제안 받기와 finish를 API로 불러 해보기를 저장한다.
 */
final class ActionListRequests {

	private ActionListRequests() {
	}

	// ---- 요청 ----

	/** {@code GET /actions?…}. 쿼리는 그대로 붙인다(없으면 {@code ""}) */
	static RestTestClient.ResponseSpec list(TestUser user, String query) {
		return user.api().get().uri("/actions" + (query.isEmpty() ? "" : "?" + query)).exchange();
	}

	/** {@code GET /actions?…&cursor=…}. 커서는 받은 값 그대로 인코딩해 붙인다 */
	static RestTestClient.ResponseSpec list(TestUser user, String query, String cursor) {
		return user.api().get()
			.uri(b -> b.path("/actions").query(query).queryParam("cursor", "{cursor}").build(cursor))
			.exchange();
	}

	/** {@code GET /actions/{actionId}} */
	static RestTestClient.ResponseSpec detail(TestUser user, String actionId) {
		return user.api().get().uri("/actions/{actionId}", actionId).exchange();
	}

	/** {@code PATCH /actions/{actionId}}, 이 본문으로 */
	static RestTestClient.ResponseSpec patch(TestUser user, String actionId, Map<String, Object> body) {
		return user.api().patch().uri("/actions/{actionId}", actionId).contentType(MediaType.APPLICATION_JSON)
			.body(body).exchange();
	}

	/** {@code GET /books/{bookId}} */
	static RestTestClient.ResponseSpec book(TestUser user, String bookId) {
		return user.api().get().uri("/books/{bookId}", bookId).exchange();
	}

	/** 목록 응답의 {@code items[].id}, 나온 순서대로 */
	static List<String> itemIds(JsonNode body) {
		List<String> ids = new ArrayList<>();
		body.get("items").forEach(item -> ids.add(item.get("id").asString()));
		return ids;
	}

	/** 목록 응답의 {@code nextCursor}. JSON null이거나 없으면 null */
	static String nextCursor(JsonNode body) {
		JsonNode cursor = body.get("nextCursor");
		return cursor == null || cursor.isNull() ? null : cursor.asString();
	}

	// ---- 준비 ----

	/** 이 제목의 책을 넣고 ID(bk_…)를 돌려준다 */
	static String addBook(TestUser user, String title) {
		return expectJson(user.api().post().uri("/books").contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("title", title)).exchange(), 201).get("id").asString();
	}

	/**
	 * 한 세션에서 저장한 결과.
	 *
	 * @param suggestionIds 받은 제안 ID, {@code slot} 순
	 * @param savedIds 저장한 해보기 ID, {@code slot} 순
	 * @param highlightIds 그 세션의 {@code confirmed} 문장 ID(hl1~hl4), 순서대로
	 * @param texts 그 문장들의 글, 같은 순서
	 */
	record Saved(String sessionId, List<String> suggestionIds, List<String> savedIds, List<String> highlightIds,
			List<String> texts) {
	}

	/**
	 * 이 책에서 "표준 세션"(문장 4개)을 마치고, LLM이 이 문구들을 주게 해 제안을 받은 뒤, 앞에서부터 {@code pick}개를 골라 finish한다.
	 * 근거는 첫 제안이 S1·S2, 둘째가 S3, 셋째가 S4다. 저장 시각은 지금 시계 그대로다.
	 */
	static Saved save(TestUser user, DataSource dataSource, FakeActionSuggester llm, String bookId, String bookTitle,
			List<String> contents, int pick) {
		Suggested sg = suggest(user, dataSource, llm, bookId, bookTitle, contents);
		List<Map<String, Object>> accept = new ArrayList<>();
		for (int i = 0; i < pick; i++) {
			accept.add(FinishRequests.pick(sg.suggestionIds().get(i)));
		}
		JsonNode body = expectJson(FinishRequests.finish(user, sg.sessionId(), UUID.randomUUID().toString(), accept),
				201);
		List<String> saved = FinishRequests.actionIds(body);
		if (!saved.equals(sg.suggestionIds().subList(0, pick))) {
			throw new IllegalStateException("준비: 저장한 해보기가 고른 것과 다르다 " + saved);
		}
		return new Saved(sg.sessionId(), sg.suggestionIds(), saved, sg.highlightIds(), sg.texts());
	}

	/** 제안까지만 받은 세션(상태 {@code generated}, 제안은 모두 {@code proposed}) */
	record Suggested(String sessionId, List<String> suggestionIds, List<String> highlightIds, List<String> texts) {
	}

	/** 이 책에서 표준 세션을 마치고 이 문구들로 제안을 받아 둔다(finish하지 않음) */
	static Suggested suggest(TestUser user, DataSource dataSource, FakeActionSuggester llm, String bookId,
			String bookTitle, List<String> contents) {
		List<String> texts = SuggestSetup.texts(bookTitle + " " + UUID.randomUUID().toString().substring(0, 8), 4);
		Completed c = completedInBook(user, new WorkerResults(dataSource), bookId, texts);
		List<String[]> sources = List.of(new String[] { "S1", "S2" }, new String[] { "S3" }, new String[] { "S4" });
		Suggestion[] answer = new Suggestion[contents.size()];
		for (int i = 0; i < contents.size(); i++) {
			answer[i] = Suggestion.of(contents.get(i), sources.get(i));
		}
		llm.answer(answer);
		JsonNode body = expectJson(SuggestRequests.suggest(user, c.sessionId()), 200);
		List<String> ids = SuggestRequests.suggestionIds(body);
		if (!SuggestRequests.contents(body).equals(contents)) {
			throw new IllegalStateException("준비: 제안이 정한 문구가 아니다 " + SuggestRequests.contents(body));
		}
		return new Suggested(c.sessionId(), ids, c.highlightIds(), texts);
	}

	private record Completed(String sessionId, List<String> highlightIds) {
	}

	/** 이 책으로 세션을 시작해 사진 한 장({@link SuggestSetup#PAGE}쪽)에 이 글들을 쓰고, 모두 골라 되짚어 보기를 마친다 */
	private static Completed completedInBook(TestUser user, WorkerResults worker, String bookId, List<String> texts) {
		String sessionId = expectJson(user.api().post().uri("/sessions").contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("bookId", bookId)).exchange(), 201).get("id").asString();
		Map<String, Object> photo = new LinkedHashMap<>();
		photo.put("shotOrder", 1);
		photo.put("pageNumber", SuggestSetup.PAGE);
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
		expectJson(user.api().put().uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
			.contentType(MediaType.APPLICATION_JSON).body(draft).exchange(), 200);

		JsonNode done = SuggestSetup.complete(user, sessionId);
		List<String> ids = new ArrayList<>();
		done.get("highlightIds").forEach(id -> ids.add(id.asString()));
		if (ids.size() != texts.size()) {
			throw new IllegalStateException("준비: 확정 문장 수가 다르다 " + ids.size() + "/" + texts.size());
		}
		return new Completed(sessionId, ids);
	}

}
