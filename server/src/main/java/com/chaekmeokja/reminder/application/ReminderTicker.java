package com.chaekmeokja.reminder.application;

import com.chaekmeokja.user.ReminderProfile;
import com.chaekmeokja.user.UserAccounts;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/**
 * 복습 예약 작업 한 번. 살아 있는 사용자를 내부 ID 순으로 {@code batch-size}명씩 끝까지 돌며 오늘 행을 만들고,
 * 보낼 때가 된 행은 푸시를 보낸다({@link ReviewPusher}).
 * <p>
 * 여러 서버에서 동시에 돌아도 된다. 하루 한 행은 유일 인덱스가 막는다. 사용자 한 명이 실패해도 다음 사람으로 간다(로그는 예외 종류와 내부 ID만).
 * 주기는 {@link ReminderSchedule}이 정한다. 테스트는 예약을 끄고 이것을 직접 부른다.
 */
@Component
public class ReminderTicker {

    private static final Logger log = LoggerFactory.getLogger(ReminderTicker.class);

    private final UserAccounts users;

    private final TodayReviewPicker picker;

    private final ReviewPusher pusher;

    private final ReminderProperties properties;

    private final Clock clock;

    ReminderTicker(
            UserAccounts users,
            TodayReviewPicker picker,
            ReviewPusher pusher,
            ReminderProperties properties,
            Clock clock) {
        this.pusher = pusher;
        this.users = users;
        this.picker = picker;
        this.properties = properties;
        this.clock = clock;
    }

    public void tick() {
        Instant now = clock.instant();
        long after = 0;
        while (true) {
            List<ReminderProfile> batch = users.reminderProfiles(after, properties.batchSize());
            for (ReminderProfile profile : batch) {
                handle(profile, now);
            }
            if (batch.size() < properties.batchSize()) {
                return;
            }
            after = batch.get(batch.size() - 1).userId();
        }
    }

    private void handle(ReminderProfile profile, Instant now) {
        try {
            pusher.pushIfDue(profile, picker.today(profile, now), now);
        } catch (RuntimeException e) {
            log.warn(
                    "복습 처리 실패 userId={} error={}",
                    profile.userId(),
                    e.getClass().getSimpleName());
        }
    }
}
