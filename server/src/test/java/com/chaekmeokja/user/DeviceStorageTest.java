package com.chaekmeokja.user;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 덮어쓴 푸시 토큰이 실제로 저장되는지(RVW-01 "갱신"). 푸시 토큰은 API로 다시 읽을 수 없어(reminder가 읽는다) DB를 본다.
 * 그래서 인수 테스트(acceptance) 밖에 둔다.
 */
class DeviceStorageTest extends AcceptanceTest {

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    @DisplayName("RVW-01 같은 기기를 새 토큰·앱 버전으로 다시 등록하면 → 행은 하나이고 새 값으로 바뀐다(소문자 ID로 저장)")
    void overwriteStoresNewToken() {
        TestUser user = signUp();
        String deviceId = UUID.randomUUID().toString().toUpperCase();
        register(user, deviceId, "push-1", "1.0.0");

        register(user, deviceId, "push-2", "1.0.1");

        Map<String, Object> row = jdbc.queryForMap(
                "select d.id, d.platform, d.push_token, d.app_version from devices d "
                        + "join users u on u.id = d.user_id where u.public_id = ?",
                user.id());
        assertThat(row)
                .containsEntry("id", deviceId.toLowerCase())
                .containsEntry("platform", "ios")
                .containsEntry("push_token", "push-2")
                .containsEntry("app_version", "1.0.1");
    }

    private static void register(TestUser user, String deviceId, String pushToken, String appVersion) {
        user.api()
                .put()
                .uri("/me/devices/{deviceId}", deviceId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("platform", "ios", "pushToken", pushToken, "appVersion", appVersion))
                .exchange()
                .expectStatus()
                .isNoContent();
    }
}
