package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.ProviderUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import tools.jackson.databind.JsonNode;

/**
 * AUTH-01 소셜 로그인과 첫 가입. {@code POST /auth/{provider}/login}(docs/dev/api/auth.md).
 */
class Auth01LoginTest extends AcceptanceTest {

	@Tag("pending")
	@ParameterizedTest(name = "{0}")
	@ValueSource(strings = { "apple", "kakao", "google", "naver" })
	@DisplayName("AUTH-01 공급자로 처음 로그인하면 → 200, 계정이 만들어지고 isNewUser true, 토큰과 user")
	void firstLoginCreatesAccount(String provider) {
		ProviderUser identity = providers().newUser(provider);

		JsonNode body = expectJson(login(identity), 200);

		assertThat(body.get("isNewUser").asBoolean()).isTrue();
		assertThat(body.get("accessToken").asString()).isNotBlank();
		assertThat(body.get("refreshToken").asString()).isNotBlank();
		assertThat(body.get("expiresIn").asInt()).isEqualTo(3600);
		assertThat(body.get("user").get("id").asString()).startsWith("us_");
		assertThat(body.get("user").get("providers").valueStream().map(JsonNode::asString).toList())
			.containsExactly(provider);
	}

	@Tag("pending")
	@ParameterizedTest(name = "{0}")
	@ValueSource(strings = { "apple", "kakao", "google", "naver" })
	@DisplayName("AUTH-01 같은 공급자로 다시 로그인하면 → 200, 기존 계정(같은 user.id)이고 isNewUser false")
	void sameProviderLogsIntoExistingAccount(String provider) {
		ProviderUser identity = providers().newUser(provider);
		String firstId = expectJson(login(identity), 200).get("user").get("id").asString();

		JsonNode again = expectJson(login(identity), 200);

		assertThat(again.get("isNewUser").asBoolean()).isFalse();
		assertThat(again.get("user").get("id").asString()).isEqualTo(firstId);
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 로그인으로 받은 액세스 토큰으로 GET /me → 200, 같은 계정과 연결된 공급자")
	void accessTokenAuthenticatesMe() {
		JsonNode login = expectJson(login(providers().newUser("naver")), 200);

		JsonNode me = expectJson(api(login.get("accessToken").asString()).get().uri("/me").exchange(), 200);

		assertThat(me.get("id").asString()).isEqualTo(login.get("user").get("id").asString());
		assertThat(me.get("providers").valueStream().map(JsonNode::asString).toList()).containsExactly("naver");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 공급자가 이메일을 주면 → user.emailMasked는 가린 값(이메일 전문이 아님)")
	void emailIsMasked() {
		ProviderUser identity = providers().newUser("google");

		JsonNode user = expectJson(login(identity), 200).get("user");

		assertThat(user.get("emailMasked").isString()).isTrue();
		assertThat(user.get("emailMasked").asString()).isNotBlank().isNotEqualTo(identity.email());
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 애플 첫 로그인 → 서버가 authorizationCode를 애플 토큰 API로 바로 교환한다")
	void appleCodeIsExchangedAtLogin() {
		ProviderUser identity = providers().newUser("apple");
		Map<String, Object> body = providers().loginBody(identity);

		expectJson(login("apple", body), 200);

		assertThat(providers().exchangedAppleCodes()).contains((String) body.get("authorizationCode"));
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 애플 authorizationCode 교환이 실패하면 → 401 PROVIDER_TOKEN_INVALID, 계정을 만들지 않는다")
	void appleCodeExchangeFailure() {
		ProviderUser identity = providers().newUser("apple");

		expectError(login("apple", providers().appleLoginBodyWithUnknownCode(identity)), 401, "PROVIDER_TOKEN_INVALID");

		assertThat(expectJson(login(identity), 200).get("isNewUser").asBoolean()).as("앞의 실패로 계정이 생기지 않았다")
			.isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 애플 identityToken이 공급자 키로 서명되지 않았으면 → 401 PROVIDER_TOKEN_INVALID")
	void appleTokenWithWrongSignature() {
		expectError(login("apple", providers().loginBodySignedByUnknownKey(providers().newUser("apple"))), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 애플 identityToken이 만료됐으면 → 401 PROVIDER_TOKEN_INVALID")
	void expiredAppleToken() {
		expectError(login("apple", providers().expiredLoginBody(providers().newUser("apple"))), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 애플 identityToken이 다른 앱(aud)에 발급됐으면 → 401 PROVIDER_TOKEN_INVALID")
	void appleTokenForOtherApp() {
		expectError(login("apple", providers().loginBodyForOtherApp(providers().newUser("apple"))), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 애플 identityToken의 nonce가 요청의 nonce와 맞지 않으면 → 401 PROVIDER_TOKEN_INVALID")
	void appleNonceMismatch() {
		expectError(login("apple", providers().appleLoginBodyWithWrongNonce(providers().newUser("apple"))), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 구글 idToken이 공급자 키로 서명되지 않았으면 → 401 PROVIDER_TOKEN_INVALID")
	void googleTokenWithWrongSignature() {
		expectError(login("google", providers().loginBodySignedByUnknownKey(providers().newUser("google"))), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 구글 idToken이 만료됐으면 → 401 PROVIDER_TOKEN_INVALID")
	void expiredGoogleToken() {
		expectError(login("google", providers().expiredLoginBody(providers().newUser("google"))), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 구글 idToken이 다른 앱(aud)에 발급됐으면 → 401 PROVIDER_TOKEN_INVALID")
	void googleTokenForOtherApp() {
		expectError(login("google", providers().loginBodyForOtherApp(providers().newUser("google"))), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@ParameterizedTest(name = "{0}")
	@ValueSource(strings = { "kakao", "naver" })
	@DisplayName("AUTH-01 공급자가 모르는 액세스 토큰이면 → 401 PROVIDER_TOKEN_INVALID")
	void unknownAccessToken(String provider) {
		expectError(login(provider, providers().unknownAccessTokenBody()), 401, "PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 다른 공급자의 토큰을 보내면(카카오 토큰을 네이버로) → 401 PROVIDER_TOKEN_INVALID")
	void tokenOfOtherProvider() {
		Map<String, Object> kakaoBody = providers().loginBody(providers().newUser("kakao"));

		expectError(login("naver", kakaoBody), 401, "PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@ParameterizedTest(name = "{0}")
	@ValueSource(strings = { "apple", "kakao", "google", "naver" })
	@DisplayName("AUTH-01 token이 없으면 → 422 VALIDATION_FAILED")
	void tokenMissing(String provider) {
		Map<String, Object> body = new HashMap<>(providers().loginBody(providers().newUser(provider)));
		body.remove("token");

		expectError(login(provider, body), 422, "VALIDATION_FAILED");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 애플인데 authorizationCode가 없으면 → 422 VALIDATION_FAILED")
	void appleCodeMissing() {
		Map<String, Object> body = new HashMap<>(providers().loginBody(providers().newUser("apple")));
		body.remove("authorizationCode");

		expectError(login("apple", body), 422, "VALIDATION_FAILED");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 같은 공급자 계정의 첫 로그인이 동시에 5번 오면 → 모두 200, 계정은 하나, isNewUser true는 한 번")
	void concurrentFirstLoginsCreateOneAccount() {
		ProviderUser identity = providers().newUser("kakao");
		List<Map<String, Object>> bodies = List.of(providers().loginBody(identity), providers().loginBody(identity),
				providers().loginBody(identity), providers().loginBody(identity), providers().loginBody(identity));

		List<ApiResponse> responses = Concurrently.run(5, i -> ApiResponse.of(login("kakao", bodies.get(i))));

		assertThat(responses).extracting(ApiResponse::status).containsOnly(200);
		assertThat(responses).extracting(r -> r.body().get("user").get("id").asString()).containsOnly(
				responses.get(0).body().get("user").get("id").asString());
		assertThat(responses).filteredOn(r -> r.body().get("isNewUser").asBoolean()).hasSize(1);
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-01 GET /me를 로그인하지 않고 부르면 → 401 UNAUTHORIZED")
	void meRequiresLogin() {
		expectLoginRequired(api(), c -> c.get().uri("/me").exchange());
	}

}
