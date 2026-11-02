package com.chaekmeokja.auth.application;

/**
 * 공급자가 확인해 준 사용자.
 *
 * @param email 공급자가 주지 않으면 {@code null}
 * @param appleRefreshToken 애플 코드 교환으로 받은 리프레시 토큰(원문). 애플이 아니면 {@code null}
 */
public record VerifiedIdentity(String provider, String providerUserId, String email, String appleRefreshToken) {
}
