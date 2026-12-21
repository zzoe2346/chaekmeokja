package com.chaekmeokja.auth;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 계정 삭제와 다른 기기의 토큰 갱신이 겹칠 때(SET-05). {@link TokenTheftRaceTest}와 같은 경합이다:
 * 삭제의 "모두 폐기"가 갱신이 아직 커밋하지 않은 새 토큰을 보지 못하고 지나가면 그 토큰이 살아남는다.
 * 삭제도 {@code UserTokenLock}을 잡아야 막힌다. 한 번에 겹치지 않을 수 있어 여러 번 돌린다.
 */
class AccountDeletionRaceTest extends AcceptanceTest {

    private static final int ROUNDS = 10;

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    @DisplayName("SET-05 계정 삭제와 같은 계정 다른 기기의 토큰 갱신이 동시에 오면 → 삭제는 202, 끝난 뒤 그 계정에 살아 있는 리프레시 토큰이 없다(10번)")
    void deletionAndRefreshLeaveNoActiveToken() {
        for (int round = 0; round < ROUNDS; round++) {
            TestUser phone = signUp();
            TestUser tablet = signUp(phone.identity());

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> ApiResponse.of(
                            i == 0
                                    ? phone.api()
                                            .method(HttpMethod.DELETE)
                                            .uri("/me")
                                            .contentType(MediaType.APPLICATION_JSON)
                                            .body(Map.of("confirm", "DELETE"))
                                            .exchange()
                                    : api().post()
                                            .uri("/auth/refresh")
                                            .contentType(MediaType.APPLICATION_JSON)
                                            .body(Map.of("refreshToken", tablet.refreshToken()))
                                            .exchange()));

            assertThat(responses.get(0).status()).as("%d번째 판", round + 1).isEqualTo(202);
            assertThat(responses.get(1).status()).as("%d번째 판", round + 1).isIn(200, 401);
            assertThat(activeTokens(phone.id())).as("%d번째 판", round + 1).isZero();
        }
    }

    @Test
    @DisplayName("SET-05 계정 삭제와 같은 애플 사용자의 로그인이 동시에 오면 → 삭제는 202, 로그인은 200, 지운 계정에 살아 있는 리프레시 토큰이 없다(10번)")
    void deletionAndLoginLeaveNoActiveTokenOnDeletedAccount() {
        for (int round = 0; round < ROUNDS; round++) {
            TestUser phone = signUp();
            Map<String, Object> loginBody = providers().loginBody(phone.identity());

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> ApiResponse.of(
                            i == 0
                                    ? phone.api()
                                            .method(HttpMethod.DELETE)
                                            .uri("/me")
                                            .contentType(MediaType.APPLICATION_JSON)
                                            .body(Map.of("confirm", "DELETE"))
                                            .exchange()
                                    : login("apple", loginBody)));

            assertThat(responses.get(0).status()).as("%d번째 판", round + 1).isEqualTo(202);
            assertThat(responses.get(1).status()).as("%d번째 판", round + 1).isEqualTo(200);
            assertThat(activeTokens(phone.id())).as("%d번째 판", round + 1).isZero();
        }
    }

    @Test
    @DisplayName("RVW-01 계정 삭제와 같은 계정의 기기 등록이 동시에 오면 → 끝난 뒤 지운 계정에 남은 기기가 없다(10번)")
    void deletionAndDeviceRegisterLeaveNoDevice() {
        for (int round = 0; round < ROUNDS; round++) {
            TestUser phone = signUp();
            String deviceId = java.util.UUID.randomUUID().toString();

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> ApiResponse.of(
                            i == 0
                                    ? phone.api()
                                            .method(HttpMethod.DELETE)
                                            .uri("/me")
                                            .contentType(MediaType.APPLICATION_JSON)
                                            .body(Map.of("confirm", "DELETE"))
                                            .exchange()
                                    : phone.api()
                                            .put()
                                            .uri("/me/devices/{id}", deviceId)
                                            .contentType(MediaType.APPLICATION_JSON)
                                            .body(Map.of(
                                                    "platform", "ios", "pushToken", "push-1", "appVersion", "1.0.0"))
                                            .exchange()));

            assertThat(responses.get(0).status()).as("%d번째 판", round + 1).isEqualTo(202);
            assertThat(responses.get(1).status()).as("%d번째 판", round + 1).isIn(204, 401);
            assertThat(jdbc.queryForObject(
                            "select count(*) from devices d join users u on u.id = d.user_id "
                                    + "where u.public_id = ?",
                            Integer.class,
                            phone.id()))
                    .as("%d번째 판", round + 1)
                    .isZero();
        }
    }

    private int activeTokens(String userPublicId) {
        return jdbc.queryForObject(
                "select count(*) from refresh_tokens t join users u on u.id = t.user_id "
                        + "where u.public_id = ? and t.revoked_at is null",
                Integer.class,
                userPublicId);
    }
}
