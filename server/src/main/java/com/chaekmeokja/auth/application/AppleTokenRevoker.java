package com.chaekmeokja.auth.application;

/**
 * 애플 리프레시 토큰 해지(D01). 외부 HTTP 호출이라 트랜잭션 밖에서 부른다. 구현은 애플 클라이언트(infra)에 있다.
 */
public interface AppleTokenRevoker {

    /**
     * @param refreshToken 애플이 코드 교환으로 준 리프레시 토큰(원문)
     * @throws RuntimeException 애플이 실패를 주거나 닿지 못하면
     */
    void revoke(String refreshToken);
}
