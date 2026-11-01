package com.chaekmeokja.common.config;

import jakarta.validation.constraints.NotBlank;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 앱 버전 안내({@code chaekmeokja.app.*}). 앱 버전이 {@code minSupportedVersion}보다 낮으면 업데이트 화면(S19)만 보여 준다.
 */
@Validated
@ConfigurationProperties("chaekmeokja.app")
public record AppVersionProperties(
		@NotBlank String minSupportedVersion,
		@NotBlank String latestVersion,
		String updateMessage) {
}
