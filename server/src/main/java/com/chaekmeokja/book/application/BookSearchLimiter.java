package com.chaekmeokja.book.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.RateLimitedException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.stereotype.Component;

/**
 * 책 찾기의 사용자당 호출 제한({@code book-search-per-minute}). 사용자마다 첫 요청부터 1분 창을 열고 그 안의 호출을 센다.
 * <p>
 * 서버 메모리에서 센다. 서버가 여러 대면 대마다 따로 세고, 다시 켜면 처음부터 센다. 카카오 키의 하루 한도를 한 사용자가 다 쓰지 않게
 * 막는 것이 목적이라 이 정도로 둔다.
 */
@Component
class BookSearchLimiter {

    private static final Duration WINDOW = Duration.ofMinutes(1);

    /** 이만큼 쌓이면 끝난 창을 지운다 */
    private static final int SWEEP_AT = 10_000;

    private final Map<String, Window> windows = new ConcurrentHashMap<>();

    private final PolicyProperties policies;

    private final Clock clock;

    BookSearchLimiter(PolicyProperties policies, Clock clock) {
        this.policies = policies;
        this.clock = clock;
    }

    /**
     * 한 번 센다.
     *
     * @throws RateLimitedException 이 창에서 한도를 넘었으면 429. {@code Retry-After}는 창이 끝날 때까지의 초
     */
    void acquire(String userPublicId) {
        Instant now = clock.instant();
        if (windows.size() >= SWEEP_AT) {
            windows.values().removeIf(w -> !now.isBefore(w.startedAt().plus(WINDOW)));
        }
        Window window = windows.compute(
                userPublicId,
                (key, current) ->
                        current == null || !now.isBefore(current.startedAt().plus(WINDOW))
                                ? new Window(now, 1)
                                : current.next());
        if (window.count() > policies.bookSearchPerMinute()) {
            long seconds = Math.max(
                    1, Duration.between(now, window.startedAt().plus(WINDOW)).toSeconds());
            throw new RateLimitedException(seconds);
        }
    }

    private record Window(Instant startedAt, int count) {

        Window next() {
            return new Window(startedAt, count + 1);
        }
    }
}
