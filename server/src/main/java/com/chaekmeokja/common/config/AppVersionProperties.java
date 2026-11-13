package com.chaekmeokja.common.config;

import jakarta.validation.constraints.NotBlank;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 앱 버전 안내({@code chaekmeokja.app.*}). 앱 버전이 {@code minSupportedVersion}보다 낮으면 업데이트 화면(S19)만 보여 준다.
 * <p>
 * 지금 약관·개인정보 처리방침·AI 처리 안내 버전도 여기 둔다. 나이 확인·약관 고지는 이 버전으로만 남긴다(AUTH-04, AUTH-05). 약관을
 * 바꾸면 이 값만 바꾼다. AI 처리 안내 버전은 동의 화면 AI 처리 줄의 안내(업체, 보내는 것, 목적)를 바꿀 때 올린다.
 */
@Validated
@ConfigurationProperties("chaekmeokja.app")
public record AppVersionProperties(
		@NotBlank String minSupportedVersion,
		@NotBlank String latestVersion,
		String updateMessage,
		@NotBlank String termsVersion,
		@NotBlank String privacyVersion,
		@NotBlank String aiProcessingVersion) {
}
