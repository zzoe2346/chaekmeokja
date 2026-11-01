package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.FakeProviders;
import com.chaekmeokja.acceptance.support.ProviderUser;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * SET-03 로그인한 계정과 연결된 공급자. {@code GET /me}의 {@code id}·{@code providers}·{@code emailMasked}
 * (docs/dev/api/settings.md). 로그인이 필요한지는 AUTH-01 인수 테스트가 이미 본다.
 */
class Set03AccountInfoTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("SET-03 이메일이 있는 카카오 계정은 → GET /me에 내 id, providers [kakao], 앞 두 글자 + *** + @도메인으로 가린 이메일")
	void showsProviderAndMaskedEmail() {
		ProviderUser kakao = providers().newUser("kakao"); // reader-…@example.com
		TestUser user = signUp(kakao);

		JsonNode me = expectJson(user.api().get().uri("/me").exchange(), 200);

		assertThat(me.get("id").asString()).isEqualTo(user.id());
		assertThat(me.get("providers").valueStream().map(JsonNode::asString).toList()).containsExactly("kakao");
		assertThat(me.get("emailMasked").asString()).isEqualTo("re***@example.com");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-03 이메일 앞부분이 두 글자뿐이면 → 첫 글자만 남기고 가린다(a***@도메인)")
	void shortLocalPartShowsOneCharacter() {
		String domain = FakeProviders.uniqueEmail().replace("@", ".");
		TestUser user = signUp(providers().newUser("google", "ab@" + domain));

		JsonNode me = expectJson(user.api().get().uri("/me").exchange(), 200);

		assertThat(me.get("emailMasked").asString()).isEqualTo("a***@" + domain);
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-03 이메일 앞부분이 세 글자면 → 앞 두 글자를 남긴다(ab***@도메인)")
	void threeCharacterLocalPartShowsTwoCharacters() {
		String domain = FakeProviders.uniqueEmail().replace("@", ".");
		TestUser user = signUp(providers().newUser("google", "abc@" + domain));

		JsonNode me = expectJson(user.api().get().uri("/me").exchange(), 200);

		assertThat(me.get("emailMasked").asString()).isEqualTo("ab***@" + domain);
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-03 이메일이 없는 계정은 → providers만 있고 emailMasked는 null(AUTH-03, P-AUTH-02)")
	void noEmailShowsProviderOnly() {
		TestUser user = signUp(providers().newUser("naver", null));

		JsonNode me = expectJson(user.api().get().uri("/me").exchange(), 200);

		assertThat(me.get("providers").valueStream().map(JsonNode::asString).toList()).containsExactly("naver");
		assertThat(me.has("emailMasked")).as("값이 없어도 키는 내려준다").isTrue();
		assertThat(me.get("emailMasked").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-03 구글을 연결한 카카오 계정은 → providers에 kakao·google 둘 다(순서 무관)")
	void linkedAccountShowsAllProviders() {
		ProviderUser kakao = providers().newUser("kakao");
		TestUser user = signUp(kakao);
		JsonNode exists = expectError(login(providers().newUser("google", kakao.email())), 409, "ACCOUNT_EXISTS");
		expectJson(api().post()
			.uri("/auth/link")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("linkToken", exists.get("details").get("linkToken").asString(), "existingProviderToken",
					providers().providerToken(kakao)))
			.exchange(), 200);

		JsonNode me = expectJson(user.api().get().uri("/me").exchange(), 200);

		assertThat(me.get("providers").valueStream().map(JsonNode::asString).toList())
			.containsExactlyInAnyOrder("kakao", "google");
		assertThat(me.get("emailMasked").asString()).isEqualTo("re***@example.com");
	}

}
