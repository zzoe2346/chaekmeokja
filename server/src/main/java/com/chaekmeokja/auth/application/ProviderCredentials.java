package com.chaekmeokja.auth.application;

/**
 * 앱이 공급자 SDK로 받아 로그인 요청에 담은 값.
 *
 * @param token 애플 identityToken(JWT). 카카오·네이버는 accessToken, 구글은 idToken
 * @param authorizationCode 애플만. 서버가 로그인 때 바로 교환한다(D01)
 * @param nonce 애플만. 앱이 만든 원래 값(identityToken에는 그 SHA-256이 들어 있다)
 */
public record ProviderCredentials(String token, String authorizationCode, String nonce) {
}
