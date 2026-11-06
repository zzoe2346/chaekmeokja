package com.chaekmeokja.acceptance.actionsuggest;

import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 해보기 지우기·되살리기 요청(docs/work/2026-11-05-action-suggest/spec.md
 * "DELETE /actions/{actionId} · POST /actions/{actionId}/restore", MY-09).
 */
final class DeleteRequests {

	private DeleteRequests() {
	}

	/** {@code DELETE /actions/{actionId}} */
	static RestTestClient.ResponseSpec delete(TestUser user, String actionId) {
		return user.api().delete().uri("/actions/{actionId}", actionId).exchange();
	}

	/** {@code POST /actions/{actionId}/restore}, 본문 없음 */
	static RestTestClient.ResponseSpec restore(TestUser user, String actionId) {
		return user.api().post().uri("/actions/{actionId}/restore", actionId).exchange();
	}

}
