package com.chaekmeokja.acceptance.support;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * 인수 테스트 바탕이 실제 서버로 요청을 보내는지, 공통 에러 형식이 HTTP로도 맞는지 본다.
 */
class AcceptanceSupportTest extends AcceptanceTest {

	@Test
	@DisplayName("없는 경로 → 404 NOT_FOUND 형식")
	void unknownPath() {
		expectError(api().get().uri("/no-such-path").exchange(), 404, "NOT_FOUND");
	}

	@Test
	@DisplayName("보안 방화벽이 거절한 경로(//)도 같은 에러 형식")
	void rejectedByFirewall() {
		expectError(api().get().uri(rawUri("//app-config")).exchange(), 400, "BAD_REQUEST");
	}

	@Test
	@DisplayName("모든 응답에 X-Request-Id가 붙는다(에러 응답 포함)")
	void requestIdOnErrors() {
		api().get().uri("/no-such-path").exchange().expectHeader().exists("X-Request-Id");
	}

	@Test
	@DisplayName("앱이 보낸 X-Request-Id는 그대로 돌려준다")
	void echoesRequestId() {
		api().get()
			.uri("/app-config")
			.header("X-Request-Id", "ios-abc-123")
			.exchange()
			.expectHeader()
			.valueEquals("X-Request-Id", "ios-abc-123");
	}

}
