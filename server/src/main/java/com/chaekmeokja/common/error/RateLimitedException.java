package com.chaekmeokja.common.error;

/**
 * {@code 429 RATE_LIMITED}. 전역 처리기가 {@code Retry-After} 헤더(초)를 붙인다.
 */
public class RateLimitedException extends BusinessException {

    private final long retryAfterSeconds;

    public RateLimitedException(long retryAfterSeconds) {
        super(ErrorCode.RATE_LIMITED);
        this.retryAfterSeconds = retryAfterSeconds;
    }

    public long retryAfterSeconds() {
        return retryAfterSeconds;
    }
}
