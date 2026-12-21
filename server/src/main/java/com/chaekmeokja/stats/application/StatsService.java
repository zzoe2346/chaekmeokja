package com.chaekmeokja.stats.application;

import com.chaekmeokja.book.BookName;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.highlight.HighlightStamp;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.session.ReadSpan;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.ReminderProfile;
import com.chaekmeokja.user.UserAccounts;
import java.time.Clock;
import java.time.Instant;
import java.time.YearMonth;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 기록 탭의 달별 기록({@code GET /stats/monthly}). 끝난 세션과 남긴 문장을 사용자 시간대의 날짜로 나눠 센다. 표가 없다.
 */
@Service
public class StatsService {

    private static final Pattern MONTH = Pattern.compile("\\d{4}-\\d{2}");

    private final Sessions sessions;

    private final Highlights highlights;

    private final Books books;

    private final UserAccounts userAccounts;

    private final Clock clock;

    StatsService(Sessions sessions, Highlights highlights, Books books, UserAccounts userAccounts, Clock clock) {
        this.sessions = sessions;
        this.highlights = highlights;
        this.books = books;
        this.userAccounts = userAccounts;
        this.clock = clock;
    }

    @Transactional
    public MonthlyStats monthly(String userPublicId, String monthParam) {
        long userId = userId(userPublicId);
        ZoneId zone = userAccounts
                .reminderProfile(userId)
                .map(ReminderProfile::zoneId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
        YearMonth current = YearMonth.from(clock.instant().atZone(zone));
        YearMonth month = monthParam == null ? current : parse(monthParam);
        if (month.isAfter(current)) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED);
        }
        Instant from = month.atDay(1).atStartOfDay(zone).toInstant();
        Instant to = month.plusMonths(1).atDay(1).atStartOfDay(zone).toInstant();

        List<ReadSpan> spans = sessions.readSpans(userId, from, to);
        List<HighlightStamp> stamps = highlights.stamps(userId, from, to);

        int daysInMonth = month.lengthOfMonth();
        long[] daySeconds = new long[daysInMonth + 1];
        boolean[] readOn = new boolean[daysInMonth + 1];
        int[] daySentences = new int[daysInMonth + 1];
        long[] parts = new long[4];
        long readSeconds = 0;
        Set<Long> bookIds = new HashSet<>();
        for (ReadSpan span : spans) {
            ZonedDateTime local = span.startedAt().atZone(zone);
            int day = local.getDayOfMonth();
            daySeconds[day] += span.readSeconds();
            readOn[day] = true;
            parts[part(local.getHour())] += span.readSeconds();
            readSeconds += span.readSeconds();
            bookIds.add(span.bookId());
        }
        int[] feelings = new int[5];
        Map<Long, Integer> perBook = new HashMap<>();
        for (HighlightStamp stamp : stamps) {
            daySentences[stamp.createdAt().atZone(zone).getDayOfMonth()]++;
            Integer rating = stamp.rating();
            if (rating != null && rating >= 1 && rating <= 5) {
                feelings[rating - 1]++;
            }
            perBook.merge(stamp.bookId(), 1, Integer::sum);
            bookIds.add(stamp.bookId());
        }

        List<MonthlyStats.Day> days = new ArrayList<>(daysInMonth);
        int readDays = 0;
        int streak = 0;
        int longest = 0;
        for (int day = 1; day <= daysInMonth; day++) {
            days.add(new MonthlyStats.Day(day, daySeconds[day], daySentences[day]));
            if (readOn[day]) {
                readDays++;
                streak++;
                longest = Math.max(longest, streak);
            } else {
                streak = 0;
            }
        }

        Map<Long, BookName> names = books.names(perBook.keySet());
        List<MonthlyStats.BookLine> bookLines = perBook.entrySet().stream()
                .filter(e -> names.containsKey(e.getKey()))
                .sorted(Map.Entry.<Long, Integer>comparingByValue(Comparator.reverseOrder())
                        .thenComparing(e -> names.get(e.getKey()).title()))
                .map(e -> new MonthlyStats.BookLine(
                        names.get(e.getKey()).publicId(), names.get(e.getKey()).title(), e.getValue()))
                .toList();

        YearMonth first = sessions.firstStartedAt(userId)
                .map(at -> YearMonth.from(at.atZone(zone)))
                .orElse(null);
        String previous =
                first != null && month.isAfter(first) ? month.minusMonths(1).toString() : null;
        String next = month.isBefore(current) ? month.plusMonths(1).toString() : null;

        return new MonthlyStats(
                month.toString(),
                zone.getId(),
                previous,
                next,
                daysInMonth,
                readDays,
                readSeconds,
                spans.size(),
                longest,
                stamps.size(),
                bookIds.size(),
                days,
                new MonthlyStats.TimeOfDay(parts[0], parts[1], parts[2], parts[3]),
                List.of(feelings[0], feelings[1], feelings[2], feelings[3], feelings[4]),
                bookLines);
    }

    /** 아침 5~12시 0, 낮 12~18시 1, 저녁 18~22시 2, 밤 22~5시 3 */
    private static int part(int hour) {
        if (hour >= 5 && hour < 12) {
            return 0;
        }
        if (hour >= 12 && hour < 18) {
            return 1;
        }
        if (hour >= 18 && hour < 22) {
            return 2;
        }
        return 3;
    }

    private static YearMonth parse(String value) {
        if (!MONTH.matcher(value).matches()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED);
        }
        try {
            return YearMonth.parse(value);
        } catch (DateTimeParseException e) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED);
        }
    }

    /** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
    private long userId(String userPublicId) {
        return userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
    }
}
