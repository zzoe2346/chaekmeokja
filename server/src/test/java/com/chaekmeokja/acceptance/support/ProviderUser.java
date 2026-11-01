package com.chaekmeokja.acceptance.support;

/**
 * 공급자 쪽 사용자 한 명. 책먹자 계정은 {@code (provider, id)}로 찾는다(P-AUTH-02).
 *
 * @param provider {@code apple}·{@code kakao}·{@code google}·{@code naver}
 * @param id 공급자 사용자 ID(애플·구글의 sub, 카카오·네이버의 id)
 * @param email 공급자가 주는 이메일. 주지 않으면 {@code null}
 */
public record ProviderUser(String provider, String id, String email) {

	/** 같은 공급자 사용자인데 공급자에 등록한 이메일만 바뀐 경우 */
	public ProviderUser withEmail(String newEmail) {
		return new ProviderUser(provider, id, newEmail);
	}

}
