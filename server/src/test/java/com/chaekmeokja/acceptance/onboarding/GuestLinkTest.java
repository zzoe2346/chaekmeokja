package com.chaekmeokja.acceptance.onboarding;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.ProviderUser;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 손님 계정에 애플 붙이기({@code POST /auth/{provider}/link}). 손님이 처음 실제로 찍기 전에 부른다.
 */
class GuestLinkTest extends AcceptanceTest {

    private RestTestClient.ResponseSpec link(TestUser caller, ProviderUser identity) {
        return caller.api()
                .post()
                .uri("/auth/{provider}/link", identity.provider())
                .contentType(MediaType.APPLICATION_JSON)
                .body(providers().loginBody(identity))
                .exchange();
    }

    @Test
    @DisplayName(
            "손님이 새 애플 계정을 붙임 → 200 같은 사용자 ID·providers [apple]·emailMasked 있음, 새 토큰으로 GET /me providers [apple], 예시 책 bookId 그대로 / 붙이기 전 손님은 providers 빈 배열")
    void guestKeepsDataAfterLink() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        String bookId = expectJson(OnboardingRequests.sampleBook(guest), 200)
                .get("bookId")
                .asString();
        assertThat(OnboardingRequests.me(guest.api()).get("providers")).isEmpty();

        JsonNode body = expectJson(link(guest, providers().newUser("apple")), 200);

        assertThat(body.get("user").get("id").asString()).isEqualTo(guest.id());
        assertThat(body.get("user").get("providers").get(0).asString()).isEqualTo("apple");
        assertThat(body.get("user").get("providers")).hasSize(1);
        assertThat(body.get("user").get("emailMasked").isNull()).isFalse();
        assertThat(body.get("isNewUser").asBoolean()).isFalse();
        TestUser linked = new TestUser(
                guest.id(),
                body.get("accessToken").asString(),
                body.get("refreshToken").asString(),
                null,
                api(body.get("accessToken").asString()));
        assertThat(OnboardingRequests.me(linked.api()).get("providers").get(0).asString())
                .isEqualTo("apple");
        assertThat(expectJson(OnboardingRequests.sampleBook(linked), 200)
                        .get("bookId")
                        .asString())
                .isEqualTo(bookId);
    }

    @Test
    @DisplayName("이미 가입한 애플 계정을 붙임 → 200 그 계정의 사용자 ID(손님과 다름)·providers [apple] / 새 애플이면 손님 ID 그대로(대조)")
    void existingAppleAccountSignsIn() {
        TestUser existing = signUp();
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);

        JsonNode body = expectJson(link(guest, existing.identity()), 200);

        assertThat(body.get("user").get("id").asString()).isEqualTo(existing.id());
        assertThat(body.get("user").get("id").asString()).isNotEqualTo(guest.id());
        assertThat(body.get("user").get("providers").get(0).asString()).isEqualTo("apple");
        assertThat(OnboardingRequests.me(guest.api()).get("providers")).isEmpty();

        // 대조: 새 애플이면 손님 계정에 붙는다
        TestUser other = OnboardingRequests.guestUser(api(), this::api);
        assertThat(expectJson(link(other, providers().newUser("apple")), 200)
                        .get("user")
                        .get("id")
                        .asString())
                .isEqualTo(other.id());
    }

    @Test
    @DisplayName("애플로 가입한 사용자가 다른 새 애플로 부름 → 200 새 사용자 ID, 부른 계정의 providers는 [apple] 하나 그대로")
    void signedInUserDoesNotGetSecondProvider() {
        TestUser apple = signUp();

        JsonNode body = expectJson(link(apple, providers().newUser("apple")), 200);

        assertThat(body.get("user").get("id").asString()).isNotEqualTo(apple.id());
        assertThat(OnboardingRequests.me(apple.api()).get("providers")).hasSize(1);
    }

    @Test
    @DisplayName("로그인 없이 붙이기 → 401 UNAUTHORIZED / 위조 애플 토큰 → 401 PROVIDER_TOKEN_INVALID, 손님 providers 빈 배열 그대로")
    void linkNeedsLoginAndValidToken() {
        expectError(
                api().post()
                        .uri("/auth/apple/link")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(providers().loginBody(providers().newUser("apple")))
                        .exchange(),
                401,
                "UNAUTHORIZED");

        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        Map<String, Object> forged =
                providers().loginBodySignedByUnknownKey(providers().newUser("apple"));
        expectError(
                guest.api()
                        .post()
                        .uri("/auth/apple/link")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(forged)
                        .exchange(),
                401,
                "PROVIDER_TOKEN_INVALID");
        assertThat(OnboardingRequests.me(guest.api()).get("providers")).isEmpty();
    }

    @Test
    @DisplayName("같은 손님이 같은 새 애플로 동시에 네 번 붙임 → 모두 200, 사용자 ID 하나(손님 ID)·providers [apple] 하나")
    void concurrentLinksMakeOneProvider() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        ProviderUser apple = providers().newUser("apple");

        List<JsonNode> bodies = Concurrently.run(4, i -> expectJson(link(guest, apple), 200));

        Set<String> ids =
                bodies.stream().map(b -> b.get("user").get("id").asString()).collect(Collectors.toSet());
        assertThat(ids).containsExactly(guest.id());
        String token = bodies.get(0).get("accessToken").asString();
        assertThat(OnboardingRequests.me(api(token)).get("providers")).hasSize(1);
    }
}
