package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.FakeProviders;
import com.chaekmeokja.acceptance.support.ProviderUser;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * P-AUTH-02 계정은 공급자 + 공급자 사용자 ID로 구분하고, 이메일은 없을 수 있으며 계정 연결 질문에만 쓴다.
 */
class PAuth02AccountIdentityTest extends AcceptanceTest {

    @Test
    @DisplayName("P-AUTH-02 같은 애플 사용자 ID면 애플 쪽 이메일이 바뀌어도 → 200, 같은 계정(isNewUser false)")
    void sameProviderUserIdIsSameAccountEvenIfEmailChanged() {
        ProviderUser identity = providers().newUser("apple");
        TestUser user = signUp(identity);

        JsonNode body = expectJson(login(identity.withEmail(FakeProviders.uniqueEmail())), 200);

        assertThat(body.get("isNewUser").asBoolean()).isFalse();
        assertThat(body.get("user").get("id").asString()).isEqualTo(user.id());
    }

    @Test
    @DisplayName("P-AUTH-02 애플의 다른 사용자 ID면 이메일이 같아도 → 묻지 않고 200, 새 계정(isNewUser true)")
    void otherProviderUserIdIsNewAccountEvenWithSameEmail() {
        ProviderUser first = providers().newUser("apple");
        TestUser user = signUp(first);

        JsonNode body = expectJson(login(providers().newUser("apple", first.email())), 200);

        assertThat(body.get("isNewUser").asBoolean()).isTrue();
        assertThat(body.get("user").get("id").asString()).isNotEqualTo(user.id());
    }

    @Test
    @DisplayName("P-AUTH-02 애플 토큰에 이메일이 없으면 → 200으로 가입되고 로그인 응답과 GET /me의 emailMasked는 null")
    void accountWithoutEmail() {
        JsonNode body = expectJson(login(providers().newUser("apple", null)), 200);

        assertThat(body.get("isNewUser").asBoolean()).isTrue();
        assertThat(body.get("user").has("emailMasked")).as("값이 없어도 키는 내려준다").isTrue();
        assertThat(body.get("user").get("emailMasked").isNull()).isTrue();
        JsonNode me = expectJson(
                api(body.get("accessToken").asString()).get().uri("/me").exchange(), 200);
        assertThat(me.has("emailMasked")).isTrue();
        assertThat(me.get("emailMasked").isNull()).isTrue();
    }
}
