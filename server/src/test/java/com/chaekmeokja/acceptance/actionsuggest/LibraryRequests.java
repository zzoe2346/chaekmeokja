package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.ArrayList;
import java.util.List;

import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 서재 조회와 책 지우기(docs/work/2026-11-05-action-suggest/spec.md "다른 모듈에 채우는 것"). 다른 패키지의 같은 도우미는
 * package-private이라 필요한 만큼 따로 둔다.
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

	/** {@code pending} 줄들의 {@code type}, 나온 순서대로 */
	static List<String> pendingTypes(JsonNode library) {
		List<String> types = new ArrayList<>();
		library.get("pending").forEach(row -> types.add(row.get("type").asString()));
		return types;
	}

	/** {@code DELETE /books/{bookId}}(LIB-05) */
	static RestTestClient.ResponseSpec deleteBook(TestUser user, String bookId) {
		return user.api().delete().uri("/books/{bookId}", bookId).exchange();
	}

}
