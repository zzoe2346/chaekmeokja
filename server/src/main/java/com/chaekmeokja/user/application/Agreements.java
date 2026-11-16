package com.chaekmeokja.user.application;

import java.time.Instant;

import com.chaekmeokja.user.domain.UserAgreement;

/**
 * 가장 최근의 가입 동의 기록(AUTH-04). api가 응답으로 옮긴다.
 */
public record Agreements(Instant agreedAt, String termsVersion, String privacyVersion) {

	static Agreements from(UserAgreement agreement) {
		return new Agreements(agreement.agreedAt(), agreement.termsVersion(), agreement.privacyVersion());
	}

}
