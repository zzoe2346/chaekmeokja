package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * AUTH-02 로그인 유지. {@code POST /auth/refresh}, {@code POST /auth/logout}(docs/dev/api/auth.md).
 * 시간에 따른 만료는 {@link PAuth01TokenLifetimeTest}가 본다.
 */
class Auth02StayLoggedInTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 리프레시 토큰으로 갱신하면 → 200, 새 액세스·리프레시 토큰(리프레시는 다른 값), 새 액세스 토큰으로 GET /me")
	void refreshIssuesNewTokens() {
		TestUser user = signUp();

		JsonNode body = expectJson(refresh(user.refreshToken()), 200);

		assertThat(body.get("refreshToken").asString()).isNotBlank().isNotEqualTo(user.refreshToken());
		assertThat(body.get("expiresIn").asInt()).isEqualTo(3600);
		JsonNode me = expectJson(api(body.get("accessToken").asString()).get().uri("/me").exchange(), 200);
		assertThat(me.get("id").asString()).isEqualTo(user.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 이미 쓴 리프레시 토큰으로 다시 갱신하면 → 401 REFRESH_TOKEN_INVALID")
	void usedRefreshTokenIsRejected() {
		TestUser user = signUp();
		expectJson(refresh(user.refreshToken()), 200);

		expectError(refresh(user.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 쓴 리프레시 토큰이 다시 오면(탈취 감지) → 그 계정의 리프레시 토큰이 모두 끊겨 다른 기기 것도 401 REFRESH_TOKEN_INVALID, 이미 나간 액세스 토큰은 만료까지 쓸 수 있다")
	void reuseRevokesAllTokensOfAccount() {
		TestUser phone = signUp();
		TestUser tablet = signUp(phone.identity());
		JsonNode rotated = expectJson(refresh(phone.refreshToken()), 200);

		expectError(refresh(phone.refreshToken()), 401, "REFRESH_TOKEN_INVALID");

		expectError(refresh(rotated.get("refreshToken").asString()), 401, "REFRESH_TOKEN_INVALID");
		expectError(refresh(tablet.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
		expectJson(api(rotated.get("accessToken").asString()).get().uri("/me").exchange(), 200);
		expectJson(tablet.api().get().uri("/me").exchange(), 200);
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 발급한 적 없는 리프레시 토큰이면 → 401 REFRESH_TOKEN_INVALID")
	void unknownRefreshToken() {
		expectError(refresh("rt_never-issued"), 401, "REFRESH_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 같은 리프레시 토큰으로 갱신이 동시에 5번 오면 → 200은 하나, 나머지는 401 REFRESH_TOKEN_INVALID, 이긴 쪽 새 토큰은 끊기지 않는다")
	void concurrentRefreshSucceedsOnce() {
		TestUser user = signUp();

		List<ApiResponse> responses = Concurrently.run(5, i -> ApiResponse.of(refresh(user.refreshToken())));

		assertThat(responses).filteredOn(r -> r.status() == 200).hasSize(1);
		assertThat(responses).filteredOn(r -> r.status() != 200)
			.hasSize(4)
			.allSatisfy(r -> {
				assertThat(r.status()).isEqualTo(401);
				assertThat(r.body().get("code").asString()).isEqualTo("REFRESH_TOKEN_INVALID");
			});
		String winner = responses.stream().filter(r -> r.status() == 200).findFirst().orElseThrow().body()
			.get("refreshToken").asString();
		expectJson(refresh(winner), 200);
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 로그아웃하면 → 204, 그 리프레시 토큰으로는 갱신할 수 없다(401 REFRESH_TOKEN_INVALID)")
	void logoutRevokesRefreshToken() {
		TestUser user = signUp();

		logout(user.api(), user.refreshToken()).expectStatus().isNoContent();

		expectError(refresh(user.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 로그아웃한 토큰이 다시 와도 → 401 REFRESH_TOKEN_INVALID만, 같은 계정의 다른 기기는 계속 갱신된다")
	void logoutOnlyEndsThatDevice() {
		TestUser phone = signUp();
		TestUser tablet = signUp(phone.identity());
		logout(phone.api(), phone.refreshToken()).expectStatus().isNoContent();

		expectError(refresh(phone.refreshToken()), 401, "REFRESH_TOKEN_INVALID");

		expectJson(refresh(tablet.refreshToken()), 200);
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 다른 사용자의 리프레시 토큰으로 로그아웃하면 → 204, 그 사용자의 토큰은 끊기지 않는다")
	void logoutCannotRevokeOthersToken() {
		TestUser me = signUp();
		TestUser other = signUp();

		logout(me.api(), other.refreshToken()).expectStatus().isNoContent();

		expectJson(refresh(other.refreshToken()), 200);
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-02 POST /auth/logout을 로그인하지 않고 부르면 → 401 UNAUTHORIZED")
	void logoutRequiresLogin() {
		TestUser user = signUp();

		expectLoginRequired(api(), c -> logout(c, user.refreshToken()));
	}

	private RestTestClient.ResponseSpec refresh(String refreshToken) {
		return api().post()
			.uri("/auth/refresh")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("refreshToken", refreshToken))
			.exchange();
	}

	private static RestTestClient.ResponseSpec logout(RestTestClient client, String refreshToken) {
		return client.post()
			.uri("/auth/logout")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("refreshToken", refreshToken))
			.exchange();
	}

}
