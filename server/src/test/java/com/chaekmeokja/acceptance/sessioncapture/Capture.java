package com.chaekmeokja.acceptance.sessioncapture;

import java.util.HashMap;
import java.util.Map;
import java.util.UUID;

import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * session-capture 인수 테스트가 함께 쓰는 요청. 응답을 확인하지 않고 그대로 돌려줘서, 테스트마다 상태 코드와 본문을 본다.
 * 성공만 필요한 사전 상태는 {@code support.Sessions}를 쓴다.
 */
final class Capture {

	/** 사진 등록 본문의 기본값. 서버가 보는 값은 docs/dev/api/session-capture.md 예시 그대로 */
	static final int BYTE_SIZE = 812345;

	private Capture() {
	}

	static RestTestClient.ResponseSpec start(TestUser user, String bookId) {
		return user.api()
			.post()
			.uri("/sessions")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("bookId", bookId))
			.exchange();
	}

	static RestTestClient.ResponseSpec get(TestUser user, String sessionId) {
		return user.api().get().uri("/sessions/{sessionId}", sessionId).exchange();
	}

	static RestTestClient.ResponseSpec end(TestUser user, String sessionId, Map<String, Object> body) {
		return user.api()
			.post()
			.uri("/sessions/{sessionId}/end", sessionId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange();
	}

	/** 사진 등록 본문. 고칠 칸만 바꿔 쓰도록 바꿀 수 있는 Map으로 준다 */
	static Map<String, Object> photo(int shotOrder) {
		Map<String, Object> body = new HashMap<>();
		body.put("shotOrder", shotOrder);
		body.put("contentType", "image/jpeg");
		body.put("byteSize", BYTE_SIZE);
		body.put("blurScore", 0.82);
		return body;
	}

	static RestTestClient.ResponseSpec register(TestUser user, String sessionId, String idempotencyKey,
			Map<String, Object> body) {
		return user.api()
			.post()
			.uri("/sessions/{sessionId}/photos", sessionId)
			.header("Idempotency-Key", idempotencyKey)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange();
	}

	/** 새 꼬리표로 사진을 등록한다 */
	static RestTestClient.ResponseSpec register(TestUser user, String sessionId, Map<String, Object> body) {
		return register(user, sessionId, newKey(), body);
	}

	static RestTestClient.ResponseSpec uploaded(TestUser user, String photoId) {
		return user.api().post().uri("/photos/{photoId}/uploaded", photoId).exchange();
	}

	static RestTestClient.ResponseSpec patchPhoto(TestUser user, String photoId, Map<String, Object> body) {
		return user.api()
			.patch()
			.uri("/photos/{photoId}", photoId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange();
	}

	static String newKey() {
		return UUID.randomUUID().toString();
	}

}
