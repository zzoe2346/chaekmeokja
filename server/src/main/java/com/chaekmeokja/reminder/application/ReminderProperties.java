package com.chaekmeokja.reminder.application;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 복습 예약 작업({@code chaekmeokja.reminder.*}).
 *
 * @param tickInterval 작업 주기
 * @param tickEnabled {@code false}면 예약하지 않는다(테스트가 {@link ReminderTicker#tick()}을 직접 부른다)
 * @param batchSize 한 번에 읽는 사용자 수
 */
@Validated
@ConfigurationProperties("chaekmeokja.reminder")
public record ReminderProperties(
        @NotNull Duration tickInterval,
        boolean tickEnabled,
        @Positive int batchSize) {}
