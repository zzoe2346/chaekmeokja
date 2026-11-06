package com.chaekmeokja.acceptance.actionsuggest;

import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 다시 제안 요청(docs/work/2026-11-05-action-suggest/spec.md "POST /sessions/{sessionId}/action-suggestions/regenerate").
 * 응답 모양은 제안 받기와 같아 읽기는 {@link SuggestRequests}를 쓴다.
 */
final class RegenerateRequests {

	private RegenerateRequests() {
	}

	/** {@code POST …/regenerate {"keepIds": […]}}. 503을 다시 보내지 않는 클라이언트로({@link NoRetryApi}) */
	static RestTestClient.ResponseSpec regenerate(TestUser user, String sessionId, List<String> keepIds) {
		return NoRetryApi.of(user).post().uri("/sessions/{sessionId}/action-suggestions/regenerate", sessionId)
			.contentType(MediaType.APPLICATION_JSON).body(Map.of("keepIds", keepIds)).exchange();
	}

}
