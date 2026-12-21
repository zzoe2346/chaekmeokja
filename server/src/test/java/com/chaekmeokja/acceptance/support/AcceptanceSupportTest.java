package com.chaekmeokja.acceptance.support;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * 인수 테스트 바탕이 실제 서버로 요청을 보내는지, 공통 에러 형식이 HTTP로도 맞는지 본다.
 */
class AcceptanceSupportTest extends AcceptanceTest {

    @Test
    @DisplayName("없는 경로 → 404 NOT_FOUND 형식")
    void unknownPath() {
        expectError(api().get().uri("/no-such-path").exchange(), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("보안 방화벽이 거절한 경로(//)도 같은 에러 형식")
    void rejectedByFirewall() {
        expectError(api().get().uri(rawUri("//app-config")).exchange(), 400, "BAD_REQUEST");
    }

    @Test
    @DisplayName("모든 응답에 X-Request-Id가 붙는다(에러 응답 포함)")
    void requestIdOnErrors() {
        api().get().uri("/no-such-path").exchange().expectHeader().exists("X-Request-Id");
    }

    @Test
    @DisplayName("앱이 보낸 X-Request-Id는 그대로 돌려준다")
    void echoesRequestId() {
        api().get()
                .uri("/app-config")
                .header("X-Request-Id", "ios-abc-123")
                .exchange()
                .expectHeader()
                .valueEquals("X-Request-Id", "ios-abc-123");
    }

    @Test
    @DisplayName("expectError는 확인한 에러 본문을 돌려준다(details 안을 더 볼 수 있게)")
    void expectErrorReturnsBody() {
        assertThat(expectError(api().get().uri("/no-such-path").exchange(), 404, "NOT_FOUND")
                        .get("details")
                        .isEmpty())
                .isTrue();
    }

    @Test
    @DisplayName("mutate로 헤더를 더한 클라이언트도 같은 서버 주소(/v1)로 간다(expectLoginRequired가 기댄다)")
    void mutatedClientKeepsBaseUrl() {
        api().mutate()
                .defaultHeader("X-Request-Id", "mutated-1")
                .build()
                .get()
                .uri("/app-config")
                .exchange()
                .expectHeader()
                .valueEquals("X-Request-Id", "mutated-1");
    }

    @Test
    @DisplayName("시계는 테스트마다 TestClock.START에서 시작한다(앞 테스트가 움직여도)")
    void clockStartsAtStartEveryTest() {
        assertThat(clock().now()).isEqualTo(TestClock.START);
        clock().advance(Duration.ofDays(400));
        assertThat(clock().now()).isEqualTo(TestClock.START.plus(Duration.ofDays(400)));
    }

    @Test
    @DisplayName("서버의 Clock 빈은 TestClock이다(서버가 테스트 시계로 시간을 잰다)")
    void serverUsesTestClock(@org.springframework.beans.factory.annotation.Autowired java.time.Clock serverClock) {
        clock().advance(Duration.ofHours(5));
        assertThat(serverClock.instant()).isEqualTo(TestClock.START.plus(Duration.ofHours(5)));
    }
}
