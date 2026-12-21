package com.chaekmeokja.stats.application;

import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * 한 달의 기록({@code GET /stats/monthly}). 날짜와 때는 사용자 시간대로 나눈다.
 *
 * @param month 이 기록의 달 {@code 2026-11}
 * @param timeZone 날짜를 나눈 시간대
 * @param previousMonth 지난달. 처음 읽은 달이거나 읽은 적이 없으면 null
 * @param nextMonth 다음 달. 이번 달이면 null
 * @param daysInMonth 이 달의 날 수
 * @param readDays 읽은 날 수(끝난 독서를 시작한 날)
 * @param readSeconds 읽은 시간(초)
 * @param sessionCount 끝난 독서 수
 * @param longestStreak 이 달 안에서 가장 길게 이어 읽은 날 수
 * @param sentenceCount 남긴 문장 수
 * @param bookCount 읽거나 문장을 남긴 책 수
 * @param days 1일부터 날마다 읽은 시간과 남긴 문장 수({@code daysInMonth}개)
 * @param timeOfDay 때마다 읽은 시간(초). 시작한 현지 시각으로 나눈다
 * @param feelings 울림 단계 1~5마다 문장 수(5개). 울림을 남기지 않은 문장은 세지 않는다
 * @param books 문장을 남긴 책, 많은 순
 */
public record MonthlyStats(
        String month,
        String timeZone,
        @Nullable String previousMonth,
        @Nullable String nextMonth,
        int daysInMonth,
        int readDays,
        long readSeconds,
        int sessionCount,
        int longestStreak,
        int sentenceCount,
        int bookCount,
        List<Day> days,
        TimeOfDay timeOfDay,
        List<Integer> feelings,
        List<BookLine> books) {

    /** 하루 */
    public record Day(int day, long readSeconds, int sentences) {}

    /** 아침 5~12시, 낮 12~18시, 저녁 18~22시, 밤 22~5시 */
    public record TimeOfDay(long morning, long afternoon, long evening, long night) {}

    /** 책 한 권에서 남긴 문장 수 */
    public record BookLine(String id, String title, int sentences) {}
}
