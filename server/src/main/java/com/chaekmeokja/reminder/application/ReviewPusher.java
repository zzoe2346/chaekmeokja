package com.chaekmeokja.reminder.application;

import java.time.Instant;
import java.time.ZonedDateTime;
import java.util.List;
import java.util.Optional;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.ReviewHighlight;
import com.chaekmeokja.reminder.domain.DailyReview;
import com.chaekmeokja.reminder.domain.DailyReviewRepository;
import com.chaekmeokja.user.Devices;
import com.chaekmeokja.user.PushTarget;
import com.chaekmeokja.user.ReminderProfile;

import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 오늘 행의 복습 푸시(RVW-01, ADR 0026). 보낼 때가 된 {@code pending} 행만, 보내기 전에 {@code sending}으로 선점해 커밋하고
 * 트랜잭션 밖에서 APNs를 부른다. 서버가 여러 대이거나 작업이 겹쳐도 한 행은 한 번만 보낸다(최대 한 번).
 */
@Component
class ReviewPusher {

	static final String TITLE = "예전에 먹은 문장, 다시 꺼내 볼까요?";

	private final DailyReviewRepository reviews;

	private final Highlights highlights;

	private final Devices devices;

	private final PushSender sender;

	private final PolicyProperties policies;

	private final TransactionTemplate tx;

	ReviewPusher(DailyReviewRepository reviews, Highlights highlights, Devices devices, PushSender sender,
			PolicyProperties policies, PlatformTransactionManager transactions) {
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
		// 서머타임으로 없는 현지 시각은 ZonedDateTime.of가 뒤로 민다(spec "푸시 보내기")
		Instant notifyAt = ZonedDateTime.of(row.reviewDate(), profile.notifyAt(), profile.zoneId()).toInstant();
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
		PushMessage message = new PushMessage(row.publicId(), highlight.get().publicId(), TITLE, highlight.get().text(),
				deadline);
		List<PushSender.DeviceResult> results = sender.send(message, targets);
		boolean anySent = results.stream().anyMatch(r -> r.outcome() == PushSender.Outcome.SENT);
		finish(row, anySent ? DailyReview.SENT : DailyReview.FAILED, now);
	}

	private Optional<ReviewHighlight> activeHighlight(long userId, long highlightId) {
		return highlights.forReview(userId, List.of(highlightId)).stream().filter(ReviewHighlight::active).findFirst();
	}

	/** {@code pending → sending}을 커밋한다. 다른 서버·다른 작업이 먼저 집었으면 {@code false} */
	private boolean claim(DailyReview row, Instant now) {
		Integer claimed = tx.execute(status -> reviews.claimPush(row.id(), now));
		return claimed != null && claimed == 1;
	}

	private void finish(DailyReview row, String status, Instant now) {
		tx.executeWithoutResult(s -> reviews.finishPush(row.id(), status, DailyReview.SENT.equals(status) ? now : null, now));
	}

}
