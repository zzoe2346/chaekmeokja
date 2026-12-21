package com.chaekmeokja.auth;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiAssertions;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.web.servlet.function.RouterFunction;
import org.springframework.web.servlet.function.RouterFunctions;
import org.springframework.web.servlet.function.ServerResponse;

/**
 * 기본은 닫힘이 컨트롤러({@code @RequestMapping}) 밖의 핸들러에도 걸린다(reviewer 지적에서).
 * RouterFunction 같은 다른 HandlerMapping이 생겨도 로그인 없이 열리지 않아야 한다.
 */
@Import(DefaultClosedHandlerTest.RouterOnlyHandler.class)
class DefaultClosedHandlerTest extends AcceptanceTest {

    @Test
    @DisplayName("컨트롤러가 아닌 핸들러(RouterFunction)도 로그인 없이 부르면 → 401 UNAUTHORIZED")
    void nonControllerHandlerNeedsLogin() {
        ApiAssertions.expectError(api().get().uri("/test-only/router").exchange(), 401, "UNAUTHORIZED");
    }

    @Test
    @DisplayName("컨트롤러가 아닌 핸들러에 틀린 토큰을 달면 → 401 UNAUTHORIZED(공개 API처럼 헤더를 버리지 않는다)")
    void nonControllerHandlerRejectsBrokenToken() {
        ApiAssertions.expectError(
                api("expired-or-broken").get().uri("/test-only/router").exchange(), 401, "UNAUTHORIZED");
    }

    @Test
    @DisplayName("컨트롤러가 아닌 핸들러에 만료된 토큰을 달면 → 401 UNAUTHORIZED")
    void nonControllerHandlerRejectsExpiredToken() {
        TestUser user = signUp();
        clock().advance(Duration.ofHours(2));

        ApiAssertions.expectError(user.api().get().uri("/test-only/router").exchange(), 401, "UNAUTHORIZED");
    }

    @Test
    @DisplayName("로그인하면 컨트롤러가 아닌 핸들러도 부를 수 있다")
    void nonControllerHandlerWithLogin() {
        TestUser user = signUp();

        user.api().get().uri("/test-only/router").exchange().expectStatus().isOk();
    }

    @Test
    @DisplayName("어느 핸들러에도 맞지 않는 경로는 로그인 없이도 → 404 NOT_FOUND(401로 숨기지 않는다)")
    void unknownPathStaysNotFound() {
        ApiAssertions.expectError(api().get().uri("/no-such-path").exchange(), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("로그인한 사용자가 없는 경로를 불러도 → 404 NOT_FOUND")
    void unknownPathWithLoginStaysNotFound() {
        TestUser user = signUp();

        ApiAssertions.expectError(user.api().get().uri("/no-such-path").exchange(), 404, "NOT_FOUND");
    }

    @TestConfiguration(proxyBeanMethods = false)
    static class RouterOnlyHandler {

        @Bean
        RouterFunction<ServerResponse> testOnlyRouter() {
            return RouterFunctions.route()
                    .GET("/v1/test-only/router", request -> ServerResponse.ok().body("ok"))
                    .build();
        }
    }
}
