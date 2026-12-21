package com.chaekmeokja.event;

import java.util.Optional;

/**
 * 멱등성 장부(IDEMPOTENCY_KEYS, ADR 0010). (사용자, 엔드포인트, 키) 한 줄로 같은 요청의 재전송을 가린다.
 * <p>
 * 쓰는 쪽 순서: {@link #begin}(별도 트랜잭션으로 {@code processing}을 커밋) → 처리 트랜잭션 끝에서 {@link #complete}(같은
 * 트랜잭션) → 처리가 실패하면 {@link #release}(별도 트랜잭션). 실패 응답은 저장하지 않는다.
 */
public interface Idempotency {

    /**
     * 처리를 시작한다. 줄이 없거나 보관 기간({@code idempotency-ttl})이 지났으면 {@code processing}으로 넣고(덮고) 빈 값을 준다.
     *
     * @param requestHash 요청 지문
     * @return 이미 {@code done}이면 저장한 응답(JSON)
     * @throws com.chaekmeokja.common.error.BusinessException 처리 중이면(지문보다 먼저) 409 IDEMPOTENCY_IN_PROGRESS, 끝난 줄의
     * 지문이 다르면 422 IDEMPOTENCY_KEY_REUSED
     */
    Optional<String> begin(long userId, String endpoint, String key, String requestHash);

    /** 처리 트랜잭션 안에서 그 줄을 {@code done} + 응답(JSON)으로 바꾼다. 처리와 함께 커밋된다 */
    void complete(long userId, String endpoint, String key, String responseJson);

    /** 처리가 실패했다. 별도 트랜잭션에서 {@code processing} 줄을 지운다 */
    void release(long userId, String endpoint, String key);
}
