package com.chaekmeokja.user.application;

import java.time.Instant;

import com.chaekmeokja.user.domain.UserAgreement;

import org.jspecify.annotations.Nullable;

/**
 * 가장 최근의 나이 확인·약관 고지 기록. api가 응답으로 옮긴다.
 *
 * @param aiProcessingVersion AI 처리 안내 버전. 이 칸을 더하기 전(V13)에 남긴 기록이면 {@code null}(AUTH-05)
 */
public record Agreements(Instant ageConfirmedAt, String termsVersion, String privacyVersion,
		@Nullable String aiProcessingVersion) {

	static Agreements from(UserAgreement agreement) {
		return new Agreements(agreement.ageConfirmedAt(), agreement.termsVersion(), agreement.privacyVersion(),
				agreement.aiProcessingVersion());
	}

}
