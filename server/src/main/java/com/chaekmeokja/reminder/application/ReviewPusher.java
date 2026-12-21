package com.chaekmeokja.reminder.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.ReviewHighlight;
import com.chaekmeokja.reminder.application.PushSender.DeviceResult;
import com.chaekmeokja.reminder.application.PushSender.Outcome;
import com.chaekmeokja.reminder.domain.DailyReview;
import com.chaekmeokja.reminder.domain.DailyReviewRepository;
import com.chaekmeokja.user.Devices;
import com.chaekmeokja.user.PushTarget;
import com.chaekmeokja.user.ReminderProfile;
import java.time.Instant;
import java.time.ZonedDateTime;
import java.util.List;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 오늘 행의 복습 푸시(RVW-01, ADR 0026). 보낼 때가 된 {@code pending} 행만, 보내기 전에 {@code sending}으로 선점해 커밋하고
 * 트랜잭션 밖에서 APNs를 부른다. 서버가 여러 대이거나 작업이 겹쳐도 한 행은 한 번만 보낸다(최대 한 번).
 */
@Component
class ReviewPusher {

    private static final Logger log = LoggerFactory.getLogger(ReviewPusher.class);

    static final String TITLE = "예전에 남긴 문장, 다시 꺼내 볼까요?";

    /** 미리보기 숨김(RVW-02). 문장 본문은 어디에도 싣지 않는다 */
    static final String HIDDEN_TITLE = "오늘의 문장이 도착했어요";

    private final DailyReviewRepository reviews;

    private final Highlights highlights;

    private final Devices devices;

    private final PushSender sender;

    private final PolicyProperties policies;

    private final TransactionTemplate tx;

    ReviewPusher(
            DailyReviewRepository reviews,
            Highlights highlights,
            Devices devices,
            PushSender sender,
            PolicyProperties policies,
            PlatformTransactionManager transactions) {
        this.reviews = reviews;
        this.highlights = highlights;
        this.devices = devices;
        this.sender = sender;
        this.policies = policies;
        this.tx = new TransactionTemplate(transactions);
    }

    /** 그 행이 지금 보낼 때면 보낸다. 아니면 아무것도 하지 않는다 */
    void pushIfDue(ReminderProfile profile, DailyReview row, Instant now) {
        if (!profile.reviewEnabled() || !DailyReview.PENDING.equals(row.pushStatus()) || row.highlightId() == null) {
            return;
        }
        // 서머타임으로 없는 현지 시각은 ZonedDateTime.of가 뒤로 민다
        Instant notifyAt = ZonedDateTime.of(row.reviewDate(), profile.notifyAt(), profile.zoneId())
                .toInstant();
        Instant deadline = notifyAt.plus(policies.reviewPushLateLimit());
        if (now.isBefore(notifyAt) || !now.isBefore(deadline)) {
            return;
        }
        Optional<ReviewHighlight> highlight = activeHighlight(profile.userId(), row.highlightId());
        if (highlight.isEmpty()) {
            return;
        }
        // 기기는 선점 전에 읽는다. 읽다 실패하면 행이 pending으로 남아 다음 차례에 다시 한다
        List<PushTarget> targets = devices.pushTargets(profile.userId());
        if (!claim(row, now)) {
            return;
        }
        if (targets.isEmpty()) {
            finish(row, DailyReview.NO_DEVICE, now);
            return;
        }
        PushMessage message = profile.hidePreview()
                ? new PushMessage(row.publicId(), highlight.get().publicId(), HIDDEN_TITLE, null, deadline)
                : new PushMessage(
                        row.publicId(),
                        highlight.get().publicId(),
                        TITLE,
                        shorten(highlight.get().text(), policies.reviewPushBodyMaxChars()),
                        deadline);
        List<DeviceResult> results = sender.send(message, targets);
        String status = status(results, row.pushAttempts() + 1);
        finish(row, status, now);
        // 결과를 먼저 쓴다. 기기 지우기가 실패해도 행이 sending에 남지 않는다
        for (int i = 0; i < targets.size(); i++) {
            if (results.get(i).outcome() == Outcome.INVALID_DEVICE) {
                devices.remove(targets.get(i).deviceId(), targets.get(i).pushToken());
            }
        }
        log.info("복습 푸시 reviewId={} devices={} status={}", row.publicId(), targets.size(), status);
    }

    /**
     * 기기들의 결과를 모은다. 하나라도 갔거나 갔을 수 있으면 {@code sent}. 모두 확실히 안 갔고 다시 할 수가 남았으면
     * {@code pending}(다음 차례, P-RVW-05). 그 밖은 {@code failed}
     */
    private String status(List<DeviceResult> results, int attempts) {
        if (results.stream().anyMatch(r -> r.outcome() == Outcome.SENT || r.outcome() == Outcome.MAYBE_SENT)) {
            return DailyReview.SENT;
        }
        boolean allRetryable = results.stream().allMatch(r -> r.outcome() == Outcome.RETRYABLE);
        return allRetryable && attempts < policies.reviewPushMaxAttempts() ? DailyReview.PENDING : DailyReview.FAILED;
    }

    /** P-RVW-06. {@code max}자(코드 포인트로 센다)를 넘으면 그 길이까지 자르고 {@code …}를 붙인다 */
    static String shorten(String text, int max) {
        if (text.codePointCount(0, text.length()) <= max) {
            return text;
        }
        return text.substring(0, text.offsetByCodePoints(0, max)) + "…";
    }

    private Optional<ReviewHighlight> activeHighlight(long userId, long highlightId) {
        return highlights.forReview(userId, List.of(highlightId)).stream()
                .filter(ReviewHighlight::active)
                .findFirst();
    }

    /** {@code pending → sending}을 커밋한다. 다른 서버·다른 작업이 먼저 집었으면 {@code false} */
    private boolean claim(DailyReview row, Instant now) {
        Integer claimed = tx.execute(status -> reviews.claimPush(row.id(), now));
        return claimed != null && claimed == 1;
    }

    private void finish(DailyReview row, String status, Instant now) {
        tx.executeWithoutResult(
                s -> reviews.finishPush(row.id(), status, DailyReview.SENT.equals(status) ? now : null, now));
    }
}
