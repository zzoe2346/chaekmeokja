package com.chaekmeokja.reminder.application;

import com.chaekmeokja.reminder.domain.DailyReviewRepository;
import com.chaekmeokja.user.AccountPurging;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** 계정을 완전히 지울 때 그 계정의 복습 기록을 지운다(P-DATA-01, {@link AccountPurging}) */
@Component
class ReminderAccountPurgingListener {

    private final DailyReviewRepository reviews;

    ReminderAccountPurgingListener(DailyReviewRepository reviews) {
        this.reviews = reviews;
    }

    @EventListener
    @Transactional
    public void on(AccountPurging event) {
        reviews.deleteAllOfUser(event.userId());
    }
}
