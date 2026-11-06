package com.chaekmeokja.acceptance.highlightmysentences;

import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 문장 상세 요청(docs/work/2026-11-05-highlight-my-sentences/spec.md "GET /highlights/{highlightId}").
 */
final class My03HighlightDetailRequests {

	private My03HighlightDetailRequests() {
	}

	/** {@code GET /highlights/{highlightId}} */
	static RestTestClient.ResponseSpec detail(TestUser user, String highlightId) {
		return user.api().get().uri("/highlights/{highlightId}", highlightId).exchange();
	}

}
