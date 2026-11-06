package com.chaekmeokja.acceptance.actionsuggest;

import java.util.ArrayList;
import java.util.List;

import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 제안 받기 요청(docs/work/2026-11-05-action-suggest/spec.md "POST /sessions/{sessionId}/action-suggestions")과 응답 읽기.
 */
final class SuggestRequests {

	private SuggestRequests() {
	}

	/** {@code POST /sessions/{sessionId}/action-suggestions}, 본문 없음. 503을 다시 보내지 않는 클라이언트로({@link NoRetryApi}) */
	static RestTestClient.ResponseSpec suggest(TestUser user, String sessionId) {
		return NoRetryApi.of(user).post().uri("/sessions/{sessionId}/action-suggestions", sessionId).exchange();
	}

	/** 응답의 {@code suggestions[].suggestionId}, 나온 순서대로 */
	static List<String> suggestionIds(JsonNode body) {
		List<String> ids = new ArrayList<>();
		body.get("suggestions").forEach(s -> ids.add(s.get("suggestionId").asString()));
		return ids;
	}

	/** 응답의 {@code suggestions[].content}, 나온 순서대로 */
	static List<String> contents(JsonNode body) {
		List<String> contents = new ArrayList<>();
		body.get("suggestions").forEach(s -> contents.add(s.get("content").asString()));
		return contents;
	}

	/** 이 제안의 {@code sources[].highlightId}, 나온 순서대로 */
	static List<String> sourceIds(JsonNode suggestion) {
		List<String> ids = new ArrayList<>();
		suggestion.get("sources").forEach(s -> ids.add(s.get("highlightId").asString()));
		return ids;
	}

}
