package com.chaekmeokja.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/** 개발용 로그인(DevTokenVerifier)을 켠 서버. 꺼진 기본값은 {@link DevLoginOffTest} */
@TestPropertySource(properties = "chaekmeokja.auth.dev-login.enabled=true")
class DevLoginOnTest extends AcceptanceTest {

	@Test
	@DisplayName("개발용 로그인을 켜면 → 같은 이름은 같은 계정, 받은 토큰으로 GET /me 200")
	void sameNameSameAccount() {
		String name = "tester-" + System.nanoTime();
		JsonNode first = expectJson(login("dev", Map.of("token", name)), 200);
		JsonNode again = expectJson(login("dev", Map.of("token", name)), 200);

		assertThat(first.get("isNewUser").asBoolean()).isTrue();
		assertThat(again.get("isNewUser").asBoolean()).isFalse();
		assertThat(again.get("user").get("id").asString()).isEqualTo(first.get("user").get("id").asString());
		expectJson(api(again.get("accessToken").asString()).get().uri("/me").exchange(), 200);
	}

	@Test
	@DisplayName("개발용 로그인을 켜도 이름 규칙(영문 소문자, 숫자, -, 40자 이하)을 어기면 → 422 VALIDATION_FAILED")
	void badNameRejected() {
		expectError(login("dev", Map.of("token", "Tester!")), 422, "VALIDATION_FAILED");
		expectError(login("dev", Map.of("token", "a".repeat(41))), 422, "VALIDATION_FAILED");
	}

}
