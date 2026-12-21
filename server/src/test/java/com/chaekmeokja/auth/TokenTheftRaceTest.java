package com.chaekmeokja.auth;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiAssertions;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 탈취 감지의 전체 폐기와 다른 기기 갱신이 겹칠 때(reviewer 지적에서). 같은 토큰끼리의 경합은 행 잠금만으로 막히지만, 이
 * 경합은 사용자 단위 잠금({@code UserTokenLock})이 있어야 막힌다.
 * <p>
 * 잠금이 없으면: 기기 B의 갱신이 B 토큰을 폐기(행 잠금)하고 새 토큰을 넣은 뒤 커밋 전에, 기기 A의 전체 폐기 UPDATE가 B 토큰
 * 행에서 기다렸다가 다시 본다. 그때는 이미 폐기돼 있고, 새 토큰은 UPDATE 스냅샷에 없어 살아남는다. 한 번에 겹치지 않을 수 있어
 * 여러 번 돌린다. 30판은 잠금을 지웠을 때 2번째 판, 잠금을 다른 연결에서 잡았을 때 3번째 판에서 실패한 실험에 맞춘 값이다.
 */
class TokenTheftRaceTest extends AcceptanceTest {

    private static final int ROUNDS = 30;

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    @DisplayName("AUTH-02 기기 A의 쓴 토큰 재사용과 기기 B의 갱신이 동시에 오면 → 끝난 뒤 그 계정에 살아 있는 리프레시 토큰이 없다")
    void reuseAndOtherDeviceRefreshLeaveNoActiveToken() {
        for (int round = 0; round < ROUNDS; round++) {
            TestUser phone = signUp();
            TestUser tablet = signUp(phone.identity());
            assertThat(tablet.id()).isEqualTo(phone.id());
            ApiAssertions.expectJson(refresh(phone.refreshToken()), 200); // phone.refreshToken()은 이제 rotated

            List<ApiResponse> responses = Concurrently.run(
                    2, i -> ApiResponse.of(refresh(i == 0 ? phone.refreshToken() : tablet.refreshToken())));

            assertThat(responses.get(0).status()).isEqualTo(401);
            assertThat(responses.get(0).body().get("code").asString()).isEqualTo("REFRESH_TOKEN_INVALID");
            assertThat(responses.get(1).status()).isIn(200, 401);

            assertThat(activeTokens(phone.id())).as("%d번째 판", round + 1).isZero();
        }
    }

    private int activeTokens(String userPublicId) {
        return jdbc.queryForObject(
                "select count(*) from refresh_tokens t join users u on u.id = t.user_id "
                        + "where u.public_id = ? and t.revoked_at is null",
                Integer.class,
                userPublicId);
    }

    private RestTestClient.ResponseSpec refresh(String refreshToken) {
        return api().post()
                .uri("/auth/refresh")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("refreshToken", refreshToken))
                .exchange();
    }
}
