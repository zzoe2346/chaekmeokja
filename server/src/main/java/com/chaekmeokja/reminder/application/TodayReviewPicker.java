package com.chaekmeokja.reminder.application;

import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.ReviewCandidate;
import com.chaekmeokja.reminder.domain.DailyReview;
import com.chaekmeokja.reminder.domain.DailyReviewRepository;
import com.chaekmeokja.user.ReminderProfile;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 사용자의 현지 오늘 행을 찾고, 없으면 오늘의 문장을 골라 만든다(P-RVW-03).
 * <ul>
 * <li>오늘 = 사용자 시간대로 본 지금의 날짜. 시간대를 바꿔 날짜가 뒤로 가면 이미 있는 그 날짜 행을 쓴다</li>
 * <li>후보: 확정되고 지우지 않은 문장 중 오늘 현지 0시 전에 남긴 것(highlight가 고른다)</li>
 * <li>한 번도 뽑히지 않은 문장이 먼저(먼저 남긴 순), 다음은 마지막으로 뽑힌 날이 가장 오래된 것</li>
 * <li>후보가 없으면 문장 없는 행을 만든다. 그날은 다시 고르지 않는다</li>
 * </ul>
 */
@Component
class TodayReviewPicker {

    private static final Comparator<ReviewCandidate> OLDEST_FIRST =
            Comparator.comparing(ReviewCandidate::createdAt).thenComparingLong(ReviewCandidate::id);

    private final DailyReviewRepository reviews;

    private final Highlights highlights;

    private final PublicIdGenerator ids;

    TodayReviewPicker(DailyReviewRepository reviews, Highlights highlights, PublicIdGenerator ids) {
        this.reviews = reviews;
        this.highlights = highlights;
        this.ids = ids;
    }

    /** 오늘 행. 없으면 골라 만든다. 동시에 불러도 행은 하나다 */
    @Transactional
    public DailyReview today(ReminderProfile profile, Instant now) {
        LocalDate today = now.atZone(profile.zoneId()).toLocalDate();
        Optional<DailyReview> existing = reviews.findByUserIdAndReviewDate(profile.userId(), today);
        if (existing.isPresent()) {
            return existing.get();
        }
        Instant startOfToday = today.atStartOfDay(profile.zoneId()).toInstant();
        Long highlightId = pick(profile.userId(), highlights.reviewCandidates(profile.userId(), startOfToday));
        reviews.insertIfAbsent(ids.generate(IdPrefix.DAILY_REVIEW), profile.userId(), highlightId, today, now);
        return reviews.findByUserIdAndReviewDate(profile.userId(), today).orElseThrow();
    }

    private Long pick(long userId, List<ReviewCandidate> candidates) {
        if (candidates.isEmpty()) {
            return null;
        }
        Map<Long, LocalDate> lastPicked = reviews.lastPicked(userId).stream()
                .collect(Collectors.toMap(
                        DailyReviewRepository.LastPicked::getHighlightId,
                        DailyReviewRepository.LastPicked::getLastDate));
        Optional<ReviewCandidate> neverPicked =
                candidates.stream().filter(c -> !lastPicked.containsKey(c.id())).min(OLDEST_FIRST);
        return neverPicked
                .or(() -> candidates.stream()
                        .min(Comparator.<ReviewCandidate, LocalDate>comparing(c -> lastPicked.get(c.id()))
                                .thenComparing(OLDEST_FIRST)))
                .map(ReviewCandidate::id)
                .orElseThrow();
    }
}
