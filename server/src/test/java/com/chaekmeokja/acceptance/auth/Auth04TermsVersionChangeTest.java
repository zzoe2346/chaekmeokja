package com.chaekmeokja.acceptance.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 약관을 바꾼 뒤(설정 {@code chaekmeokja.app.terms-version}이 {@code 2026-12-01}), 옛 약관 {@code 2026-10-01}로 동의했던 사용자가
 * 다시 확인하는 장면(AUTH-04). 처리방침 버전은 기본 설정
 * {@code 2026-10-01} 그대로다.
 * <p>
 * 설정이 다른 서버라 컨텍스트가 하나 더 뜬다. 연결 풀을 작게 두고 쉬는 연결을 남기지 않는다
 * (캐시된 컨텍스트마다 연결 풀을 잡는다). 옛 약관 버전의 기록은 API로 만들 수 없어(서버가 지금 버전만 받는다)
 * 지금 버전으로 확인한 행의 약관 버전을 {@link AgreementRows}로 옛 값으로 바꾼다.
 */
@TestPropertySource(
        properties = {
            "chaekmeokja.app.terms-version=2026-12-01",
            "spring.datasource.hikari.maximum-pool-size=1",
            "spring.datasource.hikari.minimum-idle=0",
            "spring.datasource.hikari.idle-timeout=10000"
        })
class Auth04TermsVersionChangeTest extends AcceptanceTest {

    private static final String PRIVACY = "2026-10-01";

    @Autowired
    private DataSource dataSource;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName(
            "AUTH-04 V4 약관 \"2026-10-01\"로 이미 동의한 사용자, 설정 terms-version이 \"2026-12-01\"인 서버 → 옛 버전 확인은 422 / 새 버전 확인은 200, GET /me의 termsVersion \"2026-12-01\", 그 사용자의 행 2개")
    void reconfirmAfterTermsVersionChange() {
        assertThat(environment.getProperty("chaekmeokja.app.terms-version")).isEqualTo("2026-12-01");
        TestUser user = signUp();
        AgreementRows rows = new AgreementRows(dataSource);
        expectJson(confirm(user, "2026-12-01"), 200);
        rows.setTermsVersion(user.id(), "2026-10-01");
        assertThat(me(user).get("agreements").get("termsVersion").asString()).isEqualTo("2026-10-01");
        clock().advance(Duration.ofMinutes(1));

        expectError(confirm(user, "2026-10-01"), 422, "VALIDATION_FAILED");
        JsonNode body = expectJson(confirm(user, "2026-12-01"), 200);

        JsonNode agreements = me(user).get("agreements");
        assertThat(agreements).isEqualTo(body);
        assertThat(agreements.get("termsVersion").asString()).isEqualTo("2026-12-01");
        assertThat(rows.countOf(user.id())).as("덮어쓰지 않고 쌓는다").isEqualTo(2);
    }

    private JsonNode me(TestUser user) {
        return expectJson(user.api().get().uri("/me").exchange(), 200);
    }

    private static RestTestClient.ResponseSpec confirm(TestUser user, String termsVersion) {
        return user.api()
                .post()
                .uri("/me/agreements")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("termsVersion", termsVersion, "privacyVersion", PRIVACY))
                .exchange();
    }
}
