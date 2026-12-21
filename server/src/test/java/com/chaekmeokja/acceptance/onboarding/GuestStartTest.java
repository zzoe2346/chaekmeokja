package com.chaekmeokja.acceptance.onboarding;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 손님으로 시작하기({@code POST /auth/guest}). 로그인 화면 없이 공급자 없는 계정을 만들고 토큰을 준다.
 */
class GuestStartTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "손님으로 시작 → 200 isNewUser true·providers 빈 배열·emailMasked null, 그 토큰으로 GET /me 200 providers 빈 배열 / Apple 가입자는 providers [apple]")
    void guestHasNoProviders() {
        JsonNode body = expectJson(OnboardingRequests.guest(api()), 200);
        assertThat(body.get("accessToken").asString()).isNotBlank();
        assertThat(body.get("refreshToken").asString()).startsWith("rt_");
        assertThat(body.get("isNewUser").asBoolean()).isTrue();
        assertThat(body.get("user").get("id").asString()).startsWith("us_");
        assertThat(body.get("user").get("providers")).isEmpty();
        assertThat(body.get("user").has("emailMasked")).isTrue();
        assertThat(body.get("user").get("emailMasked").isNull()).isTrue();

        JsonNode me = OnboardingRequests.me(api(body.get("accessToken").asString()));
        assertThat(me.get("id").asString()).isEqualTo(body.get("user").get("id").asString());
        assertThat(me.get("providers")).isEmpty();

        // 대조: Apple로 가입한 사용자
        TestUser apple = signUp();
        assertThat(OnboardingRequests.me(apple.api()).get("providers").get(0).asString())
                .isEqualTo("apple");
    }

    @Test
    @DisplayName("손님으로 두 번 시작 → 서로 다른 사용자")
    void eachGuestIsNewUser() {
        TestUser first = OnboardingRequests.guestUser(api(), this::api);
        TestUser second = OnboardingRequests.guestUser(api(), this::api);

        assertThat(first.id()).isNotEqualTo(second.id());
    }

    @Test
    @DisplayName("손님의 리프레시 토큰으로 갱신 → 200 새 토큰, 그 토큰으로 GET /me 200")
    void guestCanRefresh() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);

        TestUser renewed = refreshed(guest);

        assertThat(OnboardingRequests.me(renewed.api()).get("id").asString()).isEqualTo(guest.id());
    }
}
