package com.chaekmeokja.user.api;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

/**
 * {@code POST /me/agreements} 요청. 확인하지 않았거나(false·없음) 버전이 하나라도 없으면 422 VALIDATION_FAILED(검토표 해석 12).
 */
record AgreementRequest(@NotNull @AssertTrue Boolean ageConfirmed, @NotBlank String termsVersion,
		@NotBlank String privacyVersion) {
}
