package com.chaekmeokja.acceptance.support;

import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 인수 테스트의 공통 단언. 에러는 {@link #expectError}로 확인한다.
 * CI "검토표" 검사가 이 호출의 code를 읽어 conventions.md 에러 표에 있는지 본다.
 */
public final class ApiAssertions {

	private ApiAssertions() {
	}

	/** HTTP 상태, {@code code}, 비어 있지 않은 {@code message}, 객체인 {@code details}를 확인한다. */
	public static void expectError(RestTestClient.ResponseSpec response, int status, String code) {
		response.expectStatus()
			.isEqualTo(status)
			.expectBody()
			.jsonPath("$.code")
			.isEqualTo(code)
			.jsonPath("$.message")
			.isNotEmpty()
			.jsonPath("$.details")
			.isMap();
	}

}
