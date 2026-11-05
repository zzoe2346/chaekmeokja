package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.Map;

import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 사진 테스트의 준비와 확인에 쓰는 세션 요청(docs/work/2026-11-05-session-reading/spec.md).
 * sessionreading 패키지의 같은 이름 도우미는 package-private이라 필요한 만큼 따로 둔다.
 */
final class SessionRequests {

	private SessionRequests() {
	}

	/** 책을 하나 넣고 그 책으로 세션을 시작해 세션 ID(se_…)를 돌려준다 */
	static String startWithNewBook(TestUser user) {
		String bookId = BookRequests.addId(user, "사진 찍을 책");
		RestTestClient.ResponseSpec response = user.api().post().uri("/sessions")
			.contentType(MediaType.APPLICATION_JSON).body(Map.of("bookId", bookId)).exchange();
		return expectJson(response, 201).get("id").asString();
	}

	/** {@code GET /sessions/{sessionId}} */
	static RestTestClient.ResponseSpec get(TestUser user, String sessionId) {
		return user.api().get().uri("/sessions/{sessionId}", sessionId).exchange();
	}

	/** 세션의 {@code photoCount} */
	static int photoCount(TestUser user, String sessionId) {
		return expectJson(get(user, sessionId), 200).get("photoCount").asInt();
	}

	/** {@code POST /sessions/{sessionId}/end}를 {@code endedAt} 없이({@code {}}) */
	static RestTestClient.ResponseSpec end(TestUser user, String sessionId) {
		return user.api().post().uri("/sessions/{sessionId}/end", sessionId).contentType(MediaType.APPLICATION_JSON)
			.body(Map.of()).exchange();
	}

}
