package com.chaekmeokja.user;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.sql.Date;
import java.time.Duration;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 계정 삭제가 한 트랜잭션에서 남기는 것(SET-05). API로는 지운 계정을 볼 수 없어 DB를 본다.
 * 그래서 인수 테스트(acceptance) 밖에 둔다.
 */
class AccountDeletionStorageTest extends AcceptanceTest {

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    @DisplayName(
            "SET-05 지우면 → deleted_at이 찍히고 이메일·기기·공급자 연결이 지워지고, 리프레시 토큰은 account_deleted로 폐기되고, 사유는 사용자 ID 없이 UTC 날짜로 남는다")
    void deletionRecords() {
        // 지운 날이 서버 시간대가 아닌 UTC로 찍히는지 보려고 한국 시각으로는 다음 날인 시각에서 시작한다
        clock().advance(Duration.ofHours(20));
        TestUser user = signUp();
        signUp(user.identity());
        user.api()
                .put()
                .uri("/me/devices/{id}", UUID.randomUUID().toString())
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("platform", "ios", "pushToken", "push-1", "appVersion", "1.0.0"))
                .exchange()
                .expectStatus()
                .isNoContent();
        String text = "다른 앱을 써요 " + UUID.randomUUID();

        user.api()
                .method(HttpMethod.DELETE)
                .uri("/me")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("confirm", "DELETE", "reason", Map.of("code", "missing_feature", "text", text)))
                .exchange()
                .expectStatus()
                .isAccepted();

        Map<String, Object> row =
                jdbc.queryForMap("select id, email, deleted_at from users where public_id = ?", user.id());
        long userId = ((Number) row.get("id")).longValue();
        assertThat(row.get("email")).isNull();
        assertThat(row.get("deleted_at")).isNotNull();
        assertThat(count("select count(*) from devices where user_id = ?", userId))
                .isZero();
        assertThat(count("select count(*) from auth_providers where user_id = ?", userId))
                .isZero();
        List<String> reasons =
                jdbc.queryForList("select revoked_reason from refresh_tokens where user_id = ?", String.class, userId);
        assertThat(reasons).hasSize(2).containsOnly("account_deleted");
        Map<String, Object> reason = jdbc.queryForMap("select * from account_deletion_reasons where text = ?", text);
        assertThat(reason)
                .containsEntry("code", "missing_feature")
                .containsEntry("deleted_on", Date.valueOf(LocalDate.of(2026, 11, 2)))
                .doesNotContainKey("user_id");
    }

    @Test
    @DisplayName("SET-05 사유 없이 지우면 → 사유 줄을 남기지 않는다")
    void noReasonNoRow() {
        int before = count("select count(*) from account_deletion_reasons");
        TestUser user = signUp();

        user.api()
                .method(HttpMethod.DELETE)
                .uri("/me")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("confirm", "DELETE"))
                .exchange()
                .expectStatus()
                .isAccepted();

        assertThat(count("select count(*) from account_deletion_reasons")).isEqualTo(before);
    }

    private int count(String sql, Object... args) {
        return jdbc.queryForObject(sql, Integer.class, args);
    }
}
