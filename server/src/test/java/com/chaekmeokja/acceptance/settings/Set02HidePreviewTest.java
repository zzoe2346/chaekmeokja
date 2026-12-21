package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * SET-02 알림 미리보기 숨김을 켜고 끈다. {@code PATCH /me/settings}의 {@code hidePreview}.
 */
class Set02HidePreviewTest extends AcceptanceTest {

    @Test
    @DisplayName("SET-02 hidePreview를 켰다 끄면 → 200, 그때마다 GET /me에 보이고 다른 칸은 그대로")
    void toggleHidePreview() {
        TestUser user = signUp();
        expectJson(patch(user, Map.of("reviewEnabled", true, "reviewTime", "07:00")), 200);

        JsonNode on = expectJson(patch(user, Map.of("hidePreview", true)), 200);
        assertThat(on.get("settings").get("hidePreview").asBoolean()).isTrue();
        assertThat(expectJson(user.api().get().uri("/me").exchange(), 200)).isEqualTo(on);

        JsonNode off = expectJson(patch(user, Map.of("hidePreview", false)), 200);
        assertThat(off.get("settings").get("hidePreview").asBoolean()).isFalse();
        assertThat(off.get("settings").get("reviewEnabled").asBoolean()).isTrue();
        assertThat(off.get("settings").get("reviewTime").asString()).isEqualTo("07:00");
        assertThat(off.get("settings").get("timeZone").asString()).isEqualTo("Asia/Seoul");
        assertThat(off.get("onboarding").get("notificationAsked").asBoolean()).isFalse();
    }

    private static org.springframework.test.web.servlet.client.RestTestClient.ResponseSpec patch(
            TestUser user, Map<String, Object> body) {
        return user.api()
                .patch()
                .uri("/me/settings")
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }
}
