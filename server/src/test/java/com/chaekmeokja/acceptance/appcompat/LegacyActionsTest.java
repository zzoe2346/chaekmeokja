package com.chaekmeokja.acceptance.appcompat;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 해보기를 뺀 뒤 2.2.0 이하 앱의 해보기 탭이 깨지지 않게 남긴 {@code GET /actions}. 늘 빈 목록이다.
 */
class LegacyActionsTest extends AcceptanceTest {

    @Test
    @DisplayName("2.2.0 앱의 해보기 목록 GET /actions?status=todo → 200, items [], nextCursor null, counts 0·0")
    void emptyActionPage() {
        TestUser user = signUp();

        JsonNode page =
                expectJson(user.api().get().uri("/actions?status=todo&limit=20").exchange(), 200);

        assertThat(page.get("items").isArray()).isTrue();
        assertThat(page.get("items")).isEmpty();
        assertThat(page.has("nextCursor")).isTrue();
        assertThat(page.get("nextCursor").isNull()).isTrue();
        assertThat(page.get("counts").get("todo").asInt()).isZero();
        assertThat(page.get("counts").get("done").asInt()).isZero();
    }

    @Test
    @DisplayName("GET /actions 로그인 없이 → 401 / 로그인하면 → 200 (대조군)")
    void loginRequired() {
        TestUser user = signUp();

        expectLoginRequired(api(), c -> c.get().uri("/actions").exchange());
        expectJson(user.api().get().uri("/actions").exchange(), 200);
    }
}
