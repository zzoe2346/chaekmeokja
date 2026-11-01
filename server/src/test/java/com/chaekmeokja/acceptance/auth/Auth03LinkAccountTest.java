package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.FakeProviders;
import com.chaekmeokja.acceptance.support.ProviderUser;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * AUTH-03 같은 이메일의 다른 공급자를 한 계정으로 잇기. {@code POST /auth/{provider}/login}의 409와 {@code POST /auth/link}.
 * 기본 장면: 카카오(이메일 E)로 가입한 사람이 구글(같은 이메일 E)로 로그인한다.
 */
class Auth03LinkAccountTest extends AcceptanceTest {

	private static final Duration LINK_TOKEN_LIFETIME = Duration.ofMinutes(10);

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 이미 가입한 이메일로 다른 공급자 로그인 → 409 ACCOUNT_EXISTS, details.existingProvider와 lk_ linkToken")
	void sameEmailOtherProviderAsksToLink() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);

		JsonNode details = expectError(login(providers().newUser("google", kakao.email())), 409, "ACCOUNT_EXISTS")
			.get("details");
		assertThat(details.get("existingProvider").asString()).isEqualTo("kakao");
		assertThat(details.get("linkToken").asString()).startsWith("lk_");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 애플이 대리 주소가 아닌 같은 이메일을 주면 → 409 ACCOUNT_EXISTS, details.existingProvider")
	void appleWithRealEmailAsksToLink() {
		ProviderUser naver = providers().newUser("naver");
		signUp(naver);

		JsonNode details = expectError(login(providers().newUser("apple", naver.email())), 409, "ACCOUNT_EXISTS")
			.get("details");

		assertThat(details.get("existingProvider").asString()).isEqualTo("naver");
		assertThat(details.get("linkToken").asString()).startsWith("lk_");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 연결을 거절하면(link를 부르지 않음) → 계정이 생기지 않아 다시 로그인해도 409 ACCOUNT_EXISTS")
	void declineCreatesNothing() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);
		ProviderUser google = providers().newUser("google", kakao.email());
		expectError(login(google), 409, "ACCOUNT_EXISTS");

		expectError(login(google), 409, "ACCOUNT_EXISTS");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 기존 공급자로 본인 확인해 연결하면 → 200(login과 같은 모양), 기존 계정에 공급자가 추가된다")
	void linkAddsProviderToExistingAccount() {
		ProviderUser kakao = providers().newUser("kakao");
		TestUser existing = signUp(kakao);
		String linkToken = linkTokenFor(providers().newUser("google", kakao.email()));

		JsonNode body = expectJson(link(linkToken, providers().providerToken(kakao)), 200);

		assertThat(body.get("isNewUser").asBoolean()).isFalse();
		assertThat(body.get("accessToken").asString()).isNotBlank();
		assertThat(body.get("refreshToken").asString()).isNotBlank();
		assertThat(body.get("expiresIn").asInt()).isEqualTo(3600);
		assertThat(body.get("user").get("id").asString()).isEqualTo(existing.id());
		assertThat(body.get("user").get("providers").valueStream().map(JsonNode::asString).toList())
			.containsExactlyInAnyOrder("kakao", "google");
		assertThat(body.get("user").has("emailMasked")).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 연결한 뒤 새 공급자로 로그인하면 → 200, 같은 계정이고 isNewUser false")
	void linkedProviderLogsIntoSameAccount() {
		ProviderUser kakao = providers().newUser("kakao");
		TestUser existing = signUp(kakao);
		ProviderUser google = providers().newUser("google", kakao.email());
		expectJson(link(linkTokenFor(google), providers().providerToken(kakao)), 200);

		JsonNode body = expectJson(login(google), 200);

		assertThat(body.get("isNewUser").asBoolean()).isFalse();
		assertThat(body.get("user").get("id").asString()).isEqualTo(existing.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 기존 공급자 토큰이 다른 사람 것이면(이메일만 같음) → 401 PROVIDER_TOKEN_INVALID, 연결되지 않는다")
	void linkRequiresOwnerOfExistingAccount() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);
		ProviderUser google = providers().newUser("google", kakao.email());
		ProviderUser someoneElse = providers().newUser("kakao");
		signUp(someoneElse);

		expectError(link(linkTokenFor(google), providers().providerToken(someoneElse)), 401, "PROVIDER_TOKEN_INVALID");

		expectError(login(google), 409, "ACCOUNT_EXISTS");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 기존 공급자 토큰 검증이 실패하면 → 401 PROVIDER_TOKEN_INVALID")
	void linkWithInvalidExistingProviderToken() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);
		String linkToken = linkTokenFor(providers().newUser("google", kakao.email()));

		expectError(link(linkToken, (String) providers().unknownAccessTokenBody().get("token")), 401,
				"PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 linkToken은 발급 후 9분 59초까지 → 연결 200")
	void linkTokenValidJustBeforeTenMinutes() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);
		String linkToken = linkTokenFor(providers().newUser("google", kakao.email()));

		clock().advance(LINK_TOKEN_LIFETIME.minusSeconds(1));

		assertThat(expectJson(link(linkToken, providers().providerToken(kakao)), 200).get("isNewUser").asBoolean())
			.isFalse();
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 linkToken은 발급 후 딱 10분이 되면 → 401 PROVIDER_TOKEN_INVALID")
	void linkTokenExpiresAtTenMinutes() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);
		String linkToken = linkTokenFor(providers().newUser("google", kakao.email()));

		clock().advance(LINK_TOKEN_LIFETIME);

		expectError(link(linkToken, providers().providerToken(kakao)), 401, "PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 한 번 쓴 linkToken을 다시 쓰면 → 401 PROVIDER_TOKEN_INVALID")
	void linkTokenIsSingleUse() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);
		String linkToken = linkTokenFor(providers().newUser("google", kakao.email()));
		expectJson(link(linkToken, providers().providerToken(kakao)), 200);

		expectError(link(linkToken, providers().providerToken(kakao)), 401, "PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 발급한 적 없는 linkToken이면 → 401 PROVIDER_TOKEN_INVALID")
	void unknownLinkToken() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);

		expectError(link("lk_never-issued", providers().providerToken(kakao)), 401, "PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 같은 linkToken으로 연결이 동시에 2번 오면 → 200은 하나, 나머지는 401 PROVIDER_TOKEN_INVALID")
	void concurrentLinkSucceedsOnce() {
		ProviderUser kakao = providers().newUser("kakao");
		signUp(kakao);
		String linkToken = linkTokenFor(providers().newUser("google", kakao.email()));
		List<String> kakaoTokens = List.of(providers().providerToken(kakao), providers().providerToken(kakao));

		List<ApiResponse> responses = Concurrently.run(2, i -> ApiResponse.of(link(linkToken, kakaoTokens.get(i))));

		assertThat(responses).extracting(ApiResponse::status).containsExactlyInAnyOrder(200, 401);
		assertThat(responses).filteredOn(r -> r.status() == 401)
			.extracting(r -> r.body().get("code").asString())
			.containsExactly("PROVIDER_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 새 공급자가 이메일을 주지 않으면 → 묻지 않고 200, 새 계정(isNewUser true)")
	void noEmailCreatesNewAccount() {
		TestUser google = signUp(providers().newUser("google"));

		JsonNode body = expectJson(login(providers().newUser("kakao", null)), 200);

		assertThat(body.get("isNewUser").asBoolean()).isTrue();
		assertThat(body.get("user").get("id").asString()).isNotEqualTo(google.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 애플 대리 주소로 로그인하면 → 묻지 않고 200, 새 계정(isNewUser true)")
	void applePrivateRelayCreatesNewAccount() {
		signUp(providers().newUser("kakao"));

		JsonNode body = expectJson(login(providers().newApplePrivateRelayUser()), 200);

		assertThat(body.get("isNewUser").asBoolean()).isTrue();
		assertThat(body.get("user").get("providers").valueStream().map(JsonNode::asString).toList())
			.containsExactly("apple");
	}

	@Tag("pending")
	@Test
	@DisplayName("AUTH-03 같은 이메일이 다른 공급자에 없으면 → 묻지 않고 200, 새 계정(isNewUser true)")
	void noMatchingEmailCreatesNewAccount() {
		signUp(providers().newUser("kakao"));

		JsonNode body = expectJson(login(providers().newUser("google", FakeProviders.uniqueEmail())), 200);

		assertThat(body.get("isNewUser").asBoolean()).isTrue();
	}

	/** 새 공급자로 로그인해 409로 받은 linkToken */
	private String linkTokenFor(ProviderUser newProvider) {
		return expectError(login(newProvider), 409, "ACCOUNT_EXISTS").get("details").get("linkToken").asString();
	}

	private RestTestClient.ResponseSpec link(String linkToken, String existingProviderToken) {
		return api().post()
			.uri("/auth/link")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("linkToken", linkToken, "existingProviderToken", existingProviderToken))
			.exchange();
	}

}
