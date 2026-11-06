package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.FakeActionSuggester;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 골라 저장하기·넘기기 요청(docs/work/2026-11-05-action-suggest/spec.md
 * "POST /sessions/{sessionId}/action-suggestions/finish")과 응답 읽기, 그리고 그 앞의 준비(제안 세 개를 받아 둔 세션).
 * <p>
 * 본문은 {@code {"accept": [{"suggestionId": "ac_…", "content": "고친 문구"}, {"suggestionId": "ac_…"}]}}이다.
 */
final class FinishRequests {

	/** 준비에서 LLM이 주는 첫 제안 세 개. {@code slot} 1·2·3에 이 순서로 놓인다 */
	static final List<String> FIRST_CONTENTS = List.of("저장할 제안 하나", "저장할 제안 둘", "저장할 제안 셋");

	private FinishRequests() {
	}

	/** 표준 세션에서 첫 제안 세 개를 받아 둔 세션. {@code ids}는 응답의 {@code suggestionId}, {@code slot} 순 */
	record Suggested(String sessionId, List<String> ids) {
	}

	/** 표준 세션을 만들고 LLM이 {@link #FIRST_CONTENTS} 세 개를 주게 해 제안을 받아 둔다(상태 {@code generated}) */
	static Suggested suggested(TestUser user, DataSource dataSource, FakeActionSuggester llm, String bookTitle) {
		SuggestSetup.Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), bookTitle);
		llm.answer(Suggestion.of(FIRST_CONTENTS.get(0), "S1", "S2"), Suggestion.of(FIRST_CONTENTS.get(1), "S3"),
				Suggestion.of(FIRST_CONTENTS.get(2), "S4"));
		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		List<String> ids = SuggestRequests.suggestionIds(body);
		if (ids.size() != 3 || !SuggestRequests.contents(body).equals(FIRST_CONTENTS)) {
			throw new IllegalStateException("준비: 첫 제안이 정한 세 개가 아니다 " + SuggestRequests.contents(body));
		}
		return new Suggested(s.sessionId(), ids);
	}

	/** {@code POST …/finish}, 이 {@code Idempotency-Key}와 {@code accept}로. 503을 다시 보내지 않는 클라이언트로({@link NoRetryApi}) */
	static RestTestClient.ResponseSpec finish(TestUser user, String sessionId, String key,
			List<Map<String, Object>> accept) {
		return NoRetryApi.of(user).post().uri("/sessions/{sessionId}/action-suggestions/finish", sessionId)
			.header("Idempotency-Key", key).contentType(MediaType.APPLICATION_JSON).body(Map.of("accept", accept))
			.exchange();
	}

	/** {@code POST …/finish}, {@code Idempotency-Key} 헤더 없이 */
	static RestTestClient.ResponseSpec finishWithoutKey(TestUser user, String sessionId,
			List<Map<String, Object>> accept) {
		return NoRetryApi.of(user).post().uri("/sessions/{sessionId}/action-suggestions/finish", sessionId)
			.contentType(MediaType.APPLICATION_JSON).body(Map.of("accept", accept)).exchange();
	}

	/** 문구를 고치지 않고 고른 것: {@code {"suggestionId": id}} */
	static Map<String, Object> pick(String suggestionId) {
		Map<String, Object> item = new LinkedHashMap<>();
		item.put("suggestionId", suggestionId);
		return item;
	}

	/** 문구를 고쳐 고른 것: {@code {"suggestionId": id, "content": content}} */
	static Map<String, Object> pick(String suggestionId, String content) {
		Map<String, Object> item = pick(suggestionId);
		item.put("content", content);
		return item;
	}

	/** 응답의 {@code actions[].id}, 나온 순서대로 */
	static List<String> actionIds(JsonNode body) {
		List<String> ids = new ArrayList<>();
		body.get("actions").forEach(a -> ids.add(a.get("id").asString()));
		return ids;
	}

	/** 응답의 {@code actions[].content}, 나온 순서대로 */
	static List<String> actionContents(JsonNode body) {
		List<String> contents = new ArrayList<>();
		body.get("actions").forEach(a -> contents.add(a.get("content").asString()));
		return contents;
	}

	/** 응답의 {@code actions[].status}, 나온 순서대로 */
	static List<String> actionStatuses(JsonNode body) {
		List<String> statuses = new ArrayList<>();
		body.get("actions").forEach(a -> statuses.add(a.get("status").asString()));
		return statuses;
	}

}
