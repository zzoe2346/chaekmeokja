package com.chaekmeokja.auth;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/** 개발용 로그인(DevTokenVerifier)은 기본으로 꺼져 있어 다른 없는 공급자처럼 404다. 켠 경우의 검증은 DevTokenVerifierTest */
class DevLoginOffTest extends AcceptanceTest {

    @Test
    @DisplayName("개발용 로그인을 켜지 않으면 → POST /auth/dev/login 404 NOT_FOUND")
    void offByDefault() {
        expectError(login("dev", Map.of("token", "tester")), 404, "NOT_FOUND");
    }
}
