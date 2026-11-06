package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.chaekmeokja.acceptance.support.ActionLlmTest;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;

/**
 * 해보기 API 모두 로그인 필요(docs/work/2026-11-05-action-suggest/spec.md "Verify" 권한과 로그인, "모듈"의 API 목록).
 * 세션·해보기 ID는 있는 것처럼 보이는 아무 값이다. 401은 대상을 찾기 전에 나야 한다.
 */
class Act05LoginRequiredTest extends ActionLlmTest {

	private static final String SESSION = "se_" + UUID.randomUUID().toString().replace("-", "");

	private static final String ACTION = "ac_" + UUID.randomUUID().toString().replace("-", "");

	@Test
	@DisplayName("ACT-05 V56 열 개 API 모두 토큰 없음 → 401 UNAUTHORIZED")
	void allActionApisRequireLogin() {
		expectLoginRequired(api(),
				c -> c.post().uri("/sessions/{sessionId}/action-suggestions", SESSION).exchange());
		expectLoginRequired(api(),
				c -> c.post().uri("/sessions/{sessionId}/action-suggestions/regenerate", SESSION)
					.contentType(MediaType.APPLICATION_JSON).body(Map.of("keepIds", List.of())).exchange());
		expectLoginRequired(api(),
				c -> c.post().uri("/sessions/{sessionId}/action-suggestions/finish", SESSION)
					.header("Idempotency-Key", UUID.randomUUID().toString())
					.contentType(MediaType.APPLICATION_JSON).body(Map.of("accept", List.of())).exchange());
		expectLoginRequired(api(), c -> c.get().uri("/sessions/{sessionId}/summary", SESSION).exchange());
		expectLoginRequired(api(), c -> c.get().uri("/actions").exchange());
		expectLoginRequired(api(), c -> c.get().uri("/actions/{actionId}", ACTION).exchange());
		expectLoginRequired(api(),
				c -> c.patch().uri("/actions/{actionId}", ACTION).contentType(MediaType.APPLICATION_JSON)
					.body(Map.of("status", "done")).exchange());
		expectLoginRequired(api(), c -> c.delete().uri("/actions/{actionId}", ACTION).exchange());
		expectLoginRequired(api(), c -> c.post().uri("/actions/{actionId}/restore", ACTION).exchange());
	}

}
