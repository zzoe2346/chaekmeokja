package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * P-AUTH-01 토큰 유효 기간: 액세스 1시간, 리프레시 30일(쓸 때마다 새 30일).
 * 경계는 "발급 후 딱 그 시간이 되면 만료"다.
 */
class PAuth01TokenLifetimeTest extends AcceptanceTest {

    private static final Duration ACCESS = Duration.ofHours(1);

    private static final Duration REFRESH = Duration.ofDays(30);

    private static final Duration ONE_SECOND = Duration.ofSeconds(1);

    @Test
    @DisplayName("P-AUTH-01 액세스 토큰은 발급 후 59분 59초까지 → GET /me 200")
    void accessTokenValidJustBeforeOneHour() {
        TestUser user = signUp();

        clock().advance(ACCESS.minus(ONE_SECOND));

        assertThat(expectJson(user.api().get().uri("/me").exchange(), 200)
                        .get("id")
                        .asString())
                .isEqualTo(user.id());
    }

    @Test
    @DisplayName("P-AUTH-01 액세스 토큰은 발급 후 딱 1시간이 되면 → 401 UNAUTHORIZED")
    void accessTokenExpiresAtOneHour() {
        TestUser user = signUp();

        clock().advance(ACCESS);

        expectError(user.api().get().uri("/me").exchange(), 401, "UNAUTHORIZED");
    }

    @Test
    @DisplayName("P-AUTH-01 갱신으로 받은 액세스 토큰은 갱신한 때부터 1시간 → 59분 59초 200, 1시간 401 UNAUTHORIZED")
    void refreshedAccessTokenCountsFromRefresh() {
        TestUser user = signUp();
        clock().advance(Duration.ofMinutes(50));
        String accessToken =
                expectJson(refresh(user.refreshToken()), 200).get("accessToken").asString();

        clock().advance(ACCESS.minus(ONE_SECOND));
        expectJson(api(accessToken).get().uri("/me").exchange(), 200);

        clock().advance(ONE_SECOND);
        expectError(api(accessToken).get().uri("/me").exchange(), 401, "UNAUTHORIZED");
    }

    @Test
    @DisplayName("P-AUTH-01 리프레시 토큰은 발급 후 29일 23시간 59분 59초까지 → 갱신 200")
    void refreshTokenValidJustBeforeThirtyDays() {
        TestUser user = signUp();

        clock().advance(REFRESH.minus(ONE_SECOND));

        assertThat(expectJson(refresh(user.refreshToken()), 200)
                        .get("accessToken")
                        .asString())
                .isNotBlank();
    }

    @Test
    @DisplayName("P-AUTH-01 리프레시 토큰은 발급 후 딱 30일이 되면 → 401 REFRESH_TOKEN_INVALID")
    void refreshTokenExpiresAtThirtyDays() {
        TestUser user = signUp();

        clock().advance(REFRESH);

        expectError(refresh(user.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
    }

    @Test
    @DisplayName("P-AUTH-01 갱신으로 받은 리프레시 토큰은 갱신한 때부터 새 30일 → 그 직전 200, 딱 30일 401 REFRESH_TOKEN_INVALID")
    void refreshExtendsThirtyDays() {
        TestUser user = signUp();
        clock().advance(Duration.ofDays(29));
        JsonNode renewed = expectJson(refresh(user.refreshToken()), 200);

        clock().advance(REFRESH.minus(ONE_SECOND));
        String renewedAgain = expectJson(refresh(renewed.get("refreshToken").asString()), 200)
                .get("refreshToken")
                .asString();

        clock().advance(REFRESH);
        expectError(refresh(renewedAgain), 401, "REFRESH_TOKEN_INVALID");
    }

    private RestTestClient.ResponseSpec refresh(String refreshToken) {
        return api().post()
                .uri("/auth/refresh")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("refreshToken", refreshToken))
                .exchange();
    }
}
