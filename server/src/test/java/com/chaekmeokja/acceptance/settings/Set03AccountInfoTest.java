package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import tools.jackson.databind.JsonNode;

/**
 * SET-03 로그인한 계정과 공급자를 본다. {@code GET /me}의 {@code providers}, {@code emailMasked}.
 */
class Set03AccountInfoTest extends AcceptanceTest {

    @Test
    @DisplayName("SET-03 애플로 가입한 계정의 GET /me → providers [\"apple\"]")
    void linkedProviders() {
        JsonNode me = me(signUp());

        assertThat(me.get("providers").isArray()).isTrue();
        assertThat(me.get("providers")).hasSize(1);
        assertThat(me.get("providers").get(0).asString()).isEqualTo("apple");
    }

    @ParameterizedTest
    @CsvSource({
        "reader@example.com, re***@example.com",
        "abc@x.com, ab***@x.com",
        "ab@x.com, a***@x.com",
        "a@x.com, a***@x.com"
    })
    @DisplayName("SET-03 emailMasked는 @ 앞 두 글자 + *** + @도메인, 앞부분이 두 글자 이하면 첫 글자만")
    void emailMasked(String email, String masked) {
        JsonNode me = me(signUp(providers().newUser("apple", email)));

        assertThat(me.get("emailMasked").asString()).isEqualTo(masked);
    }

    @Test
    @DisplayName("SET-03 이메일이 없는 계정 → emailMasked 키는 있고 값은 null")
    void noEmail() {
        JsonNode me = me(signUp(providers().newUser("apple", null)));

        assertThat(me.has("emailMasked")).isTrue();
        assertThat(me.get("emailMasked").isNull()).isTrue();
    }

    private JsonNode me(TestUser user) {
        return expectJson(user.api().get().uri("/me").exchange(), 200);
    }
}
