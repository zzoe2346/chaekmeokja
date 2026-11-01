package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.FakeProviders;
import com.chaekmeokja.acceptance.support.ProviderUser;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * P-AUTH-02 계정은 공급자 + 공급자 사용자 ID로 구분하고, 이메일은 없을 수 있으며 계정 연결 질문에만 쓴다.
 */
class PAuth02AccountIdentityTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("P-AUTH-02 같은 공급자 사용자 ID면 공급자 쪽 이메일이 바뀌어도 → 200, 같은 계정(isNewUser false)")
	void sameProviderUserIdIsSameAccountEvenIfEmailChanged() {
		ProviderUser identity = providers().newUser("kakao");
		TestUser user = signUp(identity);

		JsonNode body = expectJson(login(identity.withEmail(FakeProviders.uniqueEmail())), 200);

		assertThat(body.get("isNewUser").asBoolean()).isFalse();
		assertThat(body.get("user").get("id").asString()).isEqualTo(user.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("P-AUTH-02 같은 공급자의 다른 사용자 ID면 이메일이 같아도 → 묻지 않고 200, 새 계정(isNewUser true)")
	void otherProviderUserIdIsNewAccountEvenWithSameEmail() {
		ProviderUser first = providers().newUser("kakao");
		TestUser user = signUp(first);

		JsonNode body = expectJson(login(providers().newUser("kakao", first.email())), 200);

		assertThat(body.get("isNewUser").asBoolean()).isTrue();
		assertThat(body.get("user").get("id").asString()).isNotEqualTo(user.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("P-AUTH-02 공급자가 이메일을 주지 않으면 → 200으로 가입되고 user.emailMasked는 null")
	void accountWithoutEmail() {
		JsonNode body = expectJson(login(providers().newUser("kakao", null)), 200);

		assertThat(body.get("isNewUser").asBoolean()).isTrue();
		assertThat(body.get("user").has("emailMasked")).as("값이 없어도 키는 내려준다").isTrue();
		assertThat(body.get("user").get("emailMasked").isNull()).isTrue();
	}

}
