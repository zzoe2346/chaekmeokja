package com.chaekmeokja.user.application;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnBooleanProperty;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** {@link AccountPurger}를 {@code cron}·{@code zone}대로(기본 하루 한 번 03:00 KST) 부른다. {@code enabled=false}면 빈이 없다 */
@Component
@ConditionalOnBooleanProperty(name = "chaekmeokja.account-purge.enabled", matchIfMissing = true)
class AccountPurgeSchedule {

    private static final Logger log = LoggerFactory.getLogger(AccountPurgeSchedule.class);

    private final AccountPurger purger;

    AccountPurgeSchedule(AccountPurger purger) {
        this.purger = purger;
    }

    @Scheduled(cron = "${chaekmeokja.account-purge.cron}", zone = "${chaekmeokja.account-purge.zone}")
    void run() {
        try {
            purger.purge();
        } catch (RuntimeException e) {
            // 고르기·세기 쿼리의 실패. 예외 메시지에 행의 값이 있을 수 있어 종류 이름만 남긴다. 다음 주기에 다시 돈다
            log.error(
                    "account purge run failed error={} cause={}",
                    e.getClass().getSimpleName(),
                    AccountPurger.rootCause(e).getClass().getSimpleName());
        }
    }
}
