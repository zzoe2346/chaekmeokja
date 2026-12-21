package com.chaekmeokja.acceptance.support;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

/**
 * 인수 테스트가 움직이는 서버 시계. 서버는 현재 시각을 주입한 {@link Clock}에서 얻으므로,
 * 이 시계를 {@code @Primary} 빈으로 두면 토큰 만료·자동 종료처럼 시간이 지나야 보이는 규칙을 API만으로 확인할 수 있다.
 * <p>
 * 시간은 저절로 흐르지 않는다. 테스트마다 {@link #START}로 돌아가고, {@link #advance}로만 움직인다.
 * 그래서 경계값(딱 1시간, 1시간 1초 전)을 초 단위로 정확히 맞출 수 있다.
 */
public final class TestClock extends Clock {

    /** 테스트마다 돌아가는 시각. 초 아래 값이 없어야 응답의 시각 문자열을 그대로 비교할 수 있다 */
    public static final Instant START = Instant.parse("2026-11-02T00:00:00Z");

    private static final TestClock SHARED = new TestClock();

    private volatile Instant now = START;

    private TestClock() {}

    /** 서버 빈과 가짜 공급자가 함께 쓰는 하나뿐인 시계 */
    static TestClock shared() {
        return SHARED;
    }

    public Instant now() {
        return now;
    }

    public void advance(Duration duration) {
        now = now.plus(duration);
    }

    public void set(Instant instant) {
        now = instant;
    }

    void reset() {
        now = START;
    }

    @Override
    public Instant instant() {
        return now;
    }

    @Override
    public ZoneId getZone() {
        return ZoneOffset.UTC;
    }

    @Override
    public Clock withZone(ZoneId zone) {
        return Clock.fixed(now, zone);
    }
}
