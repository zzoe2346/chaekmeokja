package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.FakeActionSuggester;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 지운 문장이 출처인 해보기 테스트의 준비와 요청(docs/work/2026-11-05-action-suggest/spec.md "POST /sessions/{sessionId}/action-suggestions",
 * "…/regenerate", "…/finish", "GET /sessions/{sessionId}/summary", "GET /actions · GET /actions/{actionId}").
 * actionsuggest 패키지의 같은 도우미는 package-private이라 따로 둔다. 준비는 모두 API로 하고, 워커의 페이지 문장만
 * {@link WorkerResults}로 쓴다({@link MySentenceSetup}).
 */
final class My05DeleteActionSetup {

	private My05DeleteActionSetup() {
	}

	/**
	 * 제안까지 받은 세션.
	 *
	 * @param highlightIds 그 세션의 {@code confirmed} 문장 ID, 페이지 문장 순(= LLM 입력의 S1, S2, …)
	 * @param suggestionIds 받은 제안 ID, {@code slot} 순
	 */
	record Suggested(String sessionId, List<String> highlightIds, List<String> suggestionIds) {
	}

	/** 이 책에서 이 글들을 골라 되짚어 보기를 마치고, LLM이 이 제안들을 주게 해 제안을 받아 둔다(상태 {@code generated}) */
	static Suggested suggested(TestUser user, WorkerResults worker, MySentenceRows rows, FakeActionSuggester llm,
			String bookId, List<String> texts, Suggestion... answer) {
		Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of(texts));
		List<String> highlightIds = new ArrayList<>();
		for (String text : texts) {
			highlightIds.add(rows.confirmed(c.sessionId(), text));
		}
		llm.answer(answer);
		JsonNode body = expectJson(suggest(user, c.sessionId()), 200);
		List<String> ids = new ArrayList<>();
		body.get("suggestions").forEach(s -> ids.add(s.get("suggestionId").asString()));
		if (ids.size() != answer.length) {
			throw new IllegalStateException("준비: 제안 수가 정한 것과 다르다 " + ids.size());
		}
		return new Suggested(c.sessionId(), highlightIds, ids);
	}

	/** 이 제안들을 고쳐 쓰지 않고 골라 저장한다({@code finish}). 저장한 해보기 ID를 {@code slot} 순으로 돌려준다 */
	static List<String> finish(TestUser user, String sessionId, List<String> suggestionIds) {
		List<Map<String, Object>> accept = new ArrayList<>();
		suggestionIds.forEach(id -> accept.add(Map.of("suggestionId", id)));
		JsonNode body = expectJson(NoRetryApi.of(user).post()
			.uri("/sessions/{sessionId}/action-suggestions/finish", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("accept", accept)).exchange(), 201);
		List<String> saved = new ArrayList<>();
		body.get("actions").forEach(a -> saved.add(a.get("id").asString()));
		if (!saved.equals(suggestionIds)) {
			throw new IllegalStateException("준비: 저장한 해보기가 고른 것과 다르다 " + saved);
		}
		return saved;
	}

	/** {@code POST /sessions/{sessionId}/action-suggestions}. 503을 다시 보내지 않는 클라이언트로({@link NoRetryApi}) */
	static RestTestClient.ResponseSpec suggest(TestUser user, String sessionId) {
		return NoRetryApi.of(user).post().uri("/sessions/{sessionId}/action-suggestions", sessionId).exchange();
	}

	/** {@code POST …/regenerate {"keepIds": […]}}. 503을 다시 보내지 않는 클라이언트로 */
	static RestTestClient.ResponseSpec regenerate(TestUser user, String sessionId, List<String> keepIds) {
		return NoRetryApi.of(user).post().uri("/sessions/{sessionId}/action-suggestions/regenerate", sessionId)
			.contentType(MediaType.APPLICATION_JSON).body(Map.of("keepIds", keepIds)).exchange();
	}

	/** {@code GET /actions?status=todo} */
	static RestTestClient.ResponseSpec actions(TestUser user) {
		return user.api().get().uri("/actions?status=todo").exchange();
	}

	/** {@code GET /actions/{actionId}} */
	static RestTestClient.ResponseSpec action(TestUser user, String actionId) {
		return user.api().get().uri("/actions/{actionId}", actionId).exchange();
	}

	/** {@code GET /sessions/{sessionId}/summary} */
	static RestTestClient.ResponseSpec summary(TestUser user, String sessionId) {
		return user.api().get().uri("/sessions/{sessionId}/summary", sessionId).exchange();
	}

	/** 제안 응답에서 {@code suggestionId}가 이것인 제안. 없으면 null */
	static JsonNode suggestion(JsonNode body, String suggestionId) {
		for (JsonNode s : body.get("suggestions")) {
			if (suggestionId.equals(s.get("suggestionId").asString())) {
				return s;
			}
		}
		return null;
	}

}
