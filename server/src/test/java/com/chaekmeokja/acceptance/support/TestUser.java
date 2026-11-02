package com.chaekmeokja.acceptance.support;

import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * API로 가입·로그인한 테스트 사용자. 다른 기능의 인수 테스트는 {@code AcceptanceTest.signUp()}으로 만들고 {@link #api()}로 부른다.
 *
 * @param id 응답의 {@code user.id}(us_…)
 * @param accessToken 로그인 응답의 액세스 토큰
 * @param refreshToken 로그인 응답의 리프레시 토큰
 * @param identity 로그인에 쓴 공급자 사용자
 * @param api {@code Authorization: Bearer <accessToken>}이 붙은 클라이언트
 */
public record TestUser(String id, String accessToken, String refreshToken, ProviderUser identity, RestTestClient api) {
}
