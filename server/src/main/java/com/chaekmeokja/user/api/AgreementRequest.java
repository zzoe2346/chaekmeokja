package com.chaekmeokja.user.api;

/**
 * {@code POST /me/agreements} 본문. 칸이 없거나 {@code null}이어도 여기서 막지 않고, 지금 버전과 함께 서비스가 한 번에 본다(422 VALIDATION_FAILED).
 * 옛 앱이 보내는 {@code ageConfirmed}, {@code aiProcessingVersion}은 받지 않고 넘긴다(AUTH-04).
 */
record AgreementRequest(String termsVersion, String privacyVersion) {
}
