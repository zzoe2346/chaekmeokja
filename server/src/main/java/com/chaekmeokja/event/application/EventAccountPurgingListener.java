package com.chaekmeokja.event.application;

import com.chaekmeokja.user.AccountPurging;
import java.util.Map;
import org.springframework.context.event.EventListener;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** 계정을 완전히 지울 때 그 계정의 멱등성 장부를 지운다(P-DATA-01, {@link AccountPurging}, ADR 0010) */
@Component
class EventAccountPurgingListener {

    private final NamedParameterJdbcTemplate jdbc;

    EventAccountPurgingListener(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @EventListener
    @Transactional
    public void on(AccountPurging event) {
        jdbc.update("DELETE FROM idempotency_keys WHERE user_id = :userId", Map.of("userId", event.userId()));
    }
}
