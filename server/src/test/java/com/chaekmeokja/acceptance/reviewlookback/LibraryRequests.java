package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.ArrayList;
import java.util.List;

import com.chaekmeokja.acceptance.support.TestUser;

import tools.jackson.databind.JsonNode;

/**
 * 서재 조회(docs/work/2026-11-05-review-look-back/spec.md "GET /library의 pending (REV-13)"). booklibrary 패키지의 같은
 * 도우미는 private이라 따로 둔다.
 */
final class LibraryRequests {

	private LibraryRequests() {
	}

	/** {@code GET /library}의 응답 본문(200) */
	static JsonNode library(TestUser user) {
		return expectJson(user.api().get().uri("/library").exchange(), 200);
	}

	/** {@code pending} 줄들의 {@code sessionId}, 나온 순서대로 */
	static List<String> pendingSessionIds(JsonNode library) {
		List<String> ids = new ArrayList<>();
		library.get("pending").forEach(row -> ids.add(row.get("sessionId").asString()));
		return ids;
	}

}
