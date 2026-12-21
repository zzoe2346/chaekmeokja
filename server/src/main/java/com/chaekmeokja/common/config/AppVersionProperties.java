package com.chaekmeokja.common.config;

import jakarta.validation.constraints.NotBlank;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 앱 버전 안내({@code chaekmeokja.app.*}). 앱 버전이 {@code minSupportedVersion}보다 낮으면 업데이트 화면(S19)만 보여 준다.
 * <p>
 * 지금 약관·개인정보 처리방침 버전도 여기 둔다. 가입 동의는 이 두 버전으로만 남긴다(AUTH-04). 약관을 바꾸면 이 값만 바꾼다.
 */
@Validated
@ConfigurationProperties("chaekmeokja.app")
public record AppVersionProperties(
        @NotBlank String minSupportedVersion,
        @NotBlank String latestVersion,
        String updateMessage,
        @NotBlank String termsVersion,
        @NotBlank String privacyVersion) {}
