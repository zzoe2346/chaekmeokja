package com.chaekmeokja.user.application;

import java.time.Instant;

import com.chaekmeokja.user.domain.UserAgreement;

/** 나이 확인·약관 고지 기록(AUTH-04) */
public record Agreement(Instant ageConfirmedAt, String termsVersion, String privacyVersion) {

	static Agreement of(UserAgreement a) {
		return new Agreement(a.ageConfirmedAt(), a.termsVersion(), a.privacyVersion());
	}

}
