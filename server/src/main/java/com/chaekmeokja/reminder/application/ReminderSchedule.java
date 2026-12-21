package com.chaekmeokja.reminder.application;

import org.springframework.boot.autoconfigure.condition.ConditionalOnBooleanProperty;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** {@link ReminderTicker}를 {@code tick-interval}마다 부른다. {@code tick-enabled=false}면 빈이 없다 */
@Component
@ConditionalOnBooleanProperty(name = "chaekmeokja.reminder.tick-enabled", matchIfMissing = true)
class ReminderSchedule {

    private final ReminderTicker ticker;

    ReminderSchedule(ReminderTicker ticker) {
        this.ticker = ticker;
    }

    @Scheduled(
            fixedDelayString = "${chaekmeokja.reminder.tick-interval}",
            initialDelayString = "${chaekmeokja.reminder.tick-interval}")
    void run() {
        ticker.tick();
    }
}
