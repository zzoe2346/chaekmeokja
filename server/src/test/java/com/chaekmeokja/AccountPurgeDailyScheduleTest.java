package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.scheduling.config.CronTask;
import org.springframework.scheduling.config.ScheduledTask;
import org.springframework.scheduling.config.ScheduledTaskHolder;
import org.springframework.scheduling.support.SimpleTriggerContext;

/**
 * P-DATA-01 계정 완전 삭제 예약 작업은 {@code chaekmeokja.account-purge.cron}·{@code zone}(기본 {@code 0 0 3 * * *}, {@code Asia/Seoul})대로
 * 돌고, 그 값이 맞지 않으면 서버가 뜨지 않는다.
 * <p>
 * 인수 테스트 자리(acceptance)에 두지 않는다. {@code AcceptanceTest}는 예약을 끄고({@code enabled=false}) 서버가 떠야 테스트가 돈다. 이 클래스는
 * {@link AccountPurgeSettingsStartupTest}처럼 서버 전체({@link ChaekmeokjaApplication})를 {@link SpringApplicationBuilder}로 직접 띄우고,
 * 예약 작업 목록을 읽거나 뜨는지만 본 뒤 바로 닫는다. 예약을 켠 서버도 몇 초만 떠 있어 03:00 작업이 돌지 않는다.
 * <p>
 * DB는 테스트가 함께 쓰는 컨테이너({@link TestcontainersConfiguration#POSTGRES})에 주소로만 잇는다(컨테이너를 돌려주는 빈을 두지 않는다.
 * 이 컨텍스트가 닫힐 때 컨테이너가 내려가 다른 테스트가 끊긴다). 오늘의 복습 예약은 끄고, 이벤트 다시 보내기를 끄며, 연결 풀 2·포트 0이다.
 */
class AccountPurgeDailyScheduleTest {

    /** 다음 실행 시각을 묻는 기준 시각 */
    private static final Instant BASE = Instant.parse("2026-11-15T00:00:00Z");

    /** 예약 작업 이름({@code ScheduledMethodRunnable}의 {@code 선언한 클래스.메서드})의 끝 */
    private static final String PURGE_TASK = ".AccountPurgeSchedule.run";

    @Test
    @DisplayName(
            "P-DATA-01 V3 enabled=true로 뜬 앱의 예약 작업 목록에 AccountPurgeSchedule.run이 cron 작업으로 하나, 2026-11-15T00:00:00Z 기준 다음 실행 2026-11-15T18:00:00Z / cron=0 30 4 * * *·zone=UTC → 2026-11-15T04:30:00Z / enabled=false → 목록에 없음")
    void purgeIsScheduledByCronAndZone() {
        try (ConfigurableApplicationContext context = start(Map.of("chaekmeokja.account-purge.enabled", "true"))) {
            List<ScheduledTask> purgeTasks = purgeTasks(context);

            assertThat(purgeTasks).hasSize(1);
            assertThat(purgeTasks.getFirst().getTask()).isInstanceOf(CronTask.class);
            assertThat(nextAfterBase(purgeTasks.getFirst())).isEqualTo(Instant.parse("2026-11-15T18:00:00Z"));
        }

        try (ConfigurableApplicationContext context = start(Map.of(
                "chaekmeokja.account-purge.enabled",
                "true",
                "chaekmeokja.account-purge.cron",
                "0 30 4 * * *",
                "chaekmeokja.account-purge.zone",
                "UTC"))) {
            List<ScheduledTask> purgeTasks = purgeTasks(context);

            assertThat(purgeTasks).hasSize(1);
            assertThat(purgeTasks.getFirst().getTask()).isInstanceOf(CronTask.class);
            assertThat(nextAfterBase(purgeTasks.getFirst())).isEqualTo(Instant.parse("2026-11-15T04:30:00Z"));
        }

        try (ConfigurableApplicationContext context = start(Map.of("chaekmeokja.account-purge.enabled", "false"))) {
            assertThat(purgeTasks(context)).isEmpty();
        }
    }

    @Test
    @DisplayName("P-DATA-01 V5 account-purge.cron이 빈 값이면 → 서버가 뜨지 않음 / cron=abc → 뜨지 않음 / zone이 빈 값 → 뜨지 않음 / 기본 설정은 뜸")
    void invalidCronOrZoneStopsStartup() {
        // 대조를 먼저: 예약을 켠 기본 설정은 뜬다. 아래 실패가 띄우는 방법 탓이 아님을 보인다
        assertThatCode(() -> start(Map.of("chaekmeokja.account-purge.enabled", "true"))
                        .close())
                .as("기본 설정")
                .doesNotThrowAnyException();

        assertThatThrownBy(() -> start(Map.of(
                                "chaekmeokja.account-purge.enabled", "true", "chaekmeokja.account-purge.cron", ""))
                        .close())
                .as("cron 빈 값")
                .isInstanceOf(Exception.class);
        assertThatThrownBy(() -> start(Map.of(
                                "chaekmeokja.account-purge.enabled", "true", "chaekmeokja.account-purge.cron", "abc"))
                        .close())
                .as("cron=abc")
                .isInstanceOf(Exception.class);
        assertThatThrownBy(() -> start(Map.of(
                                "chaekmeokja.account-purge.enabled", "true", "chaekmeokja.account-purge.zone", ""))
                        .close())
                .as("zone 빈 값")
                .isInstanceOf(Exception.class);
    }

    /** 이 컨텍스트의 모든 {@link ScheduledTaskHolder}가 가진 예약 작업 가운데 계정 완전 삭제 작업(같은 작업은 한 번만) */
    private static List<ScheduledTask> purgeTasks(ConfigurableApplicationContext context) {
        Set<ScheduledTask> tasks = Collections.newSetFromMap(new IdentityHashMap<>());
        context.getBeansOfType(ScheduledTaskHolder.class)
                .values()
                .forEach(holder -> tasks.addAll(holder.getScheduledTasks()));
        return tasks.stream()
                .filter(task -> task.getTask().getRunnable().toString().endsWith(PURGE_TASK))
                .toList();
    }

    /** 이 cron 작업의 trigger가 {@link #BASE}(UTC 시계)를 지금으로 보고 고른 다음 실행 시각 */
    private static Instant nextAfterBase(ScheduledTask task) {
        CronTask cron = (CronTask) task.getTask();
        return cron.getTrigger().nextExecution(new SimpleTriggerContext(Clock.fixed(BASE, ZoneOffset.UTC)));
    }

    /** 이 설정을 더해 서버를 띄운다. 뜨지 못하면 그 예외를 던진다. 닫는 것은 부른 쪽이 한다 */
    private static ConfigurableApplicationContext start(Map<String, String> overrides) {
        if (!TestcontainersConfiguration.POSTGRES.isRunning()) {
            TestcontainersConfiguration.POSTGRES.start();
        }
        Map<String, Object> properties = new LinkedHashMap<>();
        properties.put("spring.datasource.url", TestcontainersConfiguration.POSTGRES.getJdbcUrl());
        properties.put("spring.datasource.username", TestcontainersConfiguration.POSTGRES.getUsername());
        properties.put("spring.datasource.password", TestcontainersConfiguration.POSTGRES.getPassword());
        properties.put("spring.datasource.hikari.maximum-pool-size", "2"); // Flyway가 잠금과 적용에 연결 둘을 쓴다
        properties.put("spring.datasource.hikari.minimum-idle", "0");
        properties.put("server.port", "0");
        properties.put("chaekmeokja.reminder.tick-enabled", "false");
        properties.put("spring.modulith.events.republish-outstanding-events-on-restart", "false");
        properties.putAll(overrides);
        // 명령줄 인자로 준다. 기본 속성(properties(...))은 application.yml보다 약해 DB 주소가 덮이지 않는다
        String[] args = properties.entrySet().stream()
                .map(e -> "--" + e.getKey() + "=" + e.getValue())
                .toArray(String[]::new);
        return new SpringApplicationBuilder(ChaekmeokjaApplication.class).run(args);
    }
}
