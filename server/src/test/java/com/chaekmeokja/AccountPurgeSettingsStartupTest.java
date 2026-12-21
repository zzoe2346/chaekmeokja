package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.context.ConfigurableApplicationContext;

/**
 * P-DATA-01 계정 완전 삭제 설정이 맞지 않으면 서버가 뜨지 않는다: {@code account-purge-after}가 {@code account-purge-within}보다 작고,
 * {@code session-auto-end-after}와 {@code photo-upload-url-ttl} 이상이어야 한다.
 * <p>
 * 인수 테스트 자리(acceptance)에 두지 않는다. {@code AcceptanceTest}는 서버가 떠야 테스트가 돌고, 뜨지 않는 컨텍스트를 테스트 컨텍스트로
 * 띄우면 클래스가 통째로 실패한다. 그래서 이 클래스가 서버 전체({@link ChaekmeokjaApplication})를 {@link SpringApplicationBuilder}로 직접 띄우고,
 * 뜨는지(뜨면 바로 닫는다)만 본다. 검사가 어느 클래스에 있는지 모르므로 일부 설정 클래스만 묶는 {@code ApplicationContextRunner}는 쓰지 않는다.
 * <p>
 * DB는 테스트가 함께 쓰는 컨테이너({@link TestcontainersConfiguration#POSTGRES})에 주소로만 잇는다. 컨테이너를 돌려주는 빈을 이 컨텍스트에 두면
 * 컨텍스트가 닫힐 때(뜨다 실패해도 닫힌다) 컨테이너가 내려가 다른 테스트가 모두 끊긴다. 그 밖의 값:
 * <ul>
 * <li>예약 작업: 오늘의 복습·계정 완전 삭제를 끈다. 파일 지우기는 첫 실행이 5분 뒤라 뜬 컨텍스트를 바로 닫으면 돌지 않는다</li>
 * <li>{@code republish-outstanding-events-on-restart}: 끈다. 함께 쓰는 DB의 끝나지 않은 이벤트 기록을 이 서버가 다시 보내지 않게 한다</li>
 * <li>연결 풀 2(Flyway가 둘을 쓴다), 포트 0</li>
 * </ul>
 */
class AccountPurgeSettingsStartupTest {

    @Test
    @DisplayName(
            "P-DATA-01 V9 after=7d·within=7d → 서버가 뜨지 않음 / after=5h(session-auto-end-after 6h보다 작음) → 뜨지 않음 / after=5m(photo-upload-url-ttl 10m보다 작음, session-auto-end-after=1m) → 뜨지 않음 / after=6h → 뜸 / 기본 설정은 뜸")
    void invalidPurgeSettingsStopStartup() {
        // 대조를 먼저: 이 방법으로 띄운 서버가 기본 설정과 경계(같음)에서는 뜬다. 아래 실패가 띄우는 방법 탓이 아님을 보인다
        assertThatCode(() -> start(Map.of())).as("기본 설정").doesNotThrowAnyException();
        assertThatCode(() -> start(Map.of("chaekmeokja.policies.account-purge-after", "6h")))
                .as("after = session-auto-end-after")
                .doesNotThrowAnyException();

        assertThatThrownBy(() -> start(Map.of(
                        "chaekmeokja.policies.account-purge-after",
                        "7d",
                        "chaekmeokja.policies.account-purge-within",
                        "7d")))
                .as("after = within")
                .isInstanceOf(Exception.class);
        assertThatThrownBy(() -> start(Map.of("chaekmeokja.policies.account-purge-after", "5h")))
                .as("after < session-auto-end-after")
                .isInstanceOf(Exception.class);
        assertThatThrownBy(() -> start(Map.of(
                        "chaekmeokja.policies.account-purge-after",
                        "5m",
                        "chaekmeokja.policies.session-auto-end-after",
                        "1m")))
                .as("after < photo-upload-url-ttl")
                .isInstanceOf(Exception.class);
    }

    /** 이 설정을 더해 서버를 띄운다. 뜨면 바로 닫는다. 뜨지 못하면 그 예외를 던진다 */
    private static void start(Map<String, String> overrides) {
        if (!TestcontainersConfiguration.POSTGRES.isRunning()) {
            TestcontainersConfiguration.POSTGRES.start();
        }
        Map<String, Object> properties = new LinkedHashMap<>();
        properties.put("spring.datasource.url", TestcontainersConfiguration.POSTGRES.getJdbcUrl());
        properties.put("spring.datasource.username", TestcontainersConfiguration.POSTGRES.getUsername());
        properties.put("spring.datasource.password", TestcontainersConfiguration.POSTGRES.getPassword());
        properties.put("spring.datasource.hikari.maximum-pool-size", "2"); // Flyway가 잠금과 적용에 연결 둘을 쓴다
        properties.put("spring.datasource.hikari.minimum-idle", "0"); // 뜨다 실패하거나 닫을 때까지 쉬는 연결을 채우지 않는다
        properties.put("server.port", "0");
        properties.put("chaekmeokja.reminder.tick-enabled", "false");
        properties.put("chaekmeokja.account-purge.enabled", "false");
        properties.put("spring.modulith.events.republish-outstanding-events-on-restart", "false");
        properties.putAll(overrides);
        // 명령줄 인자로 준다. 기본 속성(properties(...))은 application.yml보다 약해 DB 주소가 덮이지 않는다
        String[] args = properties.entrySet().stream()
                .map(e -> "--" + e.getKey() + "=" + e.getValue())
                .toArray(String[]::new);
        try (ConfigurableApplicationContext context =
                new SpringApplicationBuilder(ChaekmeokjaApplication.class).run(args)) {
            // 떴다. 닫는다
        }
    }
}
