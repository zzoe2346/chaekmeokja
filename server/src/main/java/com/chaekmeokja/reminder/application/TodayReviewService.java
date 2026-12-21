package com.chaekmeokja.reminder.application;

import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.ReviewHighlight;
import com.chaekmeokja.reminder.TodayReview;
import com.chaekmeokja.reminder.TodayReviews;
import com.chaekmeokja.reminder.domain.DailyReview;
import com.chaekmeokja.user.UserAccounts;
import java.time.Clock;
import java.util.List;
import java.util.Optional;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** {@link TodayReviews} 구현. 고르기와 만들기는 예약 작업과 같은 {@link TodayReviewPicker}가 한다 */
@Service
class TodayReviewService implements TodayReviews {

    private final UserAccounts users;

    private final TodayReviewPicker picker;

    private final Highlights highlights;

    private final Clock clock;

    TodayReviewService(UserAccounts users, TodayReviewPicker picker, Highlights highlights, Clock clock) {
        this.users = users;
        this.picker = picker;
        this.highlights = highlights;
        this.clock = clock;
    }

    @Override
    @Transactional
    public Optional<TodayReview> today(long userId) {
        return users.reminderProfile(userId)
                .map(profile -> picker.today(profile, clock.instant()))
                .filter(row -> row.highlightId() != null)
                .filter(row -> active(userId, row))
                .map(row -> new TodayReview(row.publicId(), row.highlightId()));
    }

    /** 오늘 문장이 지금도 확정되고 지우지 않은 것인지. 지웠으면 그날은 복습이 없다 */
    private boolean active(long userId, DailyReview row) {
        List<ReviewHighlight> found = highlights.forReview(userId, List.of(row.highlightId()));
        return !found.isEmpty() && found.get(0).active();
    }
}
