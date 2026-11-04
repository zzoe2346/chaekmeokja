package com.chaekmeokja.user.application;

import java.time.Instant;

import com.chaekmeokja.user.domain.UserAgreement;

/** 가장 최근의 나이 확인·약관 고지 기록. api가 응답으로 옮긴다 */
public record Agreements(Instant ageConfirmedAt, String termsVersion, String privacyVersion) {

	static Agreements from(UserAgreement agreement) {
		return new Agreements(agreement.ageConfirmedAt(), agreement.termsVersion(), agreement.privacyVersion());
	}

}
