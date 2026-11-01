package com.chaekmeokja.acceptance.support;

import java.util.Map;
import java.util.UUID;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 독서 세션과 사진 등록(docs/dev/api/session-capture.md)을 사전 상태로 만드는 도우미. 서재의 "진행 중 세션",
 * "이어서 하기", 책 삭제 규칙처럼 세션이 있어야 보이는 것을 library 인수 테스트가 API로 만들 때 쓴다.
 * 세션·사진 API 자체의 규칙(응답 모양, 에러)은 session-capture 인수 테스트가 본다. 여기서는 성공 상태만 확인한다.
 */
public final class Sessions {

	private Sessions() {
	}

	/** {@code POST /sessions}로 독서를 시작하고(201) 세션 ID(se_…)를 돌려준다 */
	public static String start(TestUser user, String bookId) {
		return ApiAssertions.expectJson(user.api()
			.post()
			.uri("/sessions")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("bookId", bookId))
			.exchange(), 201).get("id").asString();
	}

	/** {@code GET /sessions/{id}}(200)의 세션 본문 */
	public static JsonNode get(TestUser user, String sessionId) {
		return ApiAssertions.expectJson(user.api().get().uri("/sessions/{sessionId}", sessionId).exchange(), 200);
	}

	/** {@code POST /sessions/{id}/end}를 서버 시각으로 부르고(200) 세션 본문을 돌려준다 */
	public static JsonNode end(TestUser user, String sessionId) {
		return ApiAssertions.expectJson(user.api()
			.post()
			.uri("/sessions/{sessionId}/end", sessionId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of())
			.exchange(), 200);
	}

	/**
	 * {@code POST /sessions/{id}/photos}로 사진을 등록하고(201) 사진 ID(ph_…)를 돌려준다. 파일은 올리지 않는다
	 * (업로드 완료 통보와 분석은 session-capture·review 인수 테스트 몫).
	 */
	public static String registerPhoto(TestUser user, String sessionId, int shotOrder) {
		Map<String, Object> body = Map.of("shotOrder", shotOrder, "contentType", "image/jpeg", "byteSize", 812345,
				"blurScore", 0.82);
		RestTestClient.ResponseSpec response = user.api()
			.post()
			.uri("/sessions/{sessionId}/photos", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString())
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange();
		return ApiAssertions.expectJson(response, 201).get("photoId").asString();
	}

}
