package com.chaekmeokja.common.config;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.context.properties.bind.validation.BindValidationException;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Configuration;

/**
 * AI 처리 안내 버전({@code chaekmeokja.app.ai-processing-version})이 비어 있으면 서버가 뜨지 않는다
 * (docs/work/2026-11-13-user-ai-consent/spec.md "서버 설정", V1). 서버 전체를 띄우지 않고 {@link AppVersionProperties}만 묶어 본다.
 * 다른 칸은 모두 맞는 값을 주어, 실패가 AI 처리 칸 때문인지만 본다.
 */
class AppVersionPropertiesAiProcessingTest {

	private final ApplicationContextRunner runner = new ApplicationContextRunner()
		.withUserConfiguration(Bind.class)
		.withPropertyValues("chaekmeokja.app.min-supported-version=1.0.0", "chaekmeokja.app.latest-version=1.0.0",
				"chaekmeokja.app.terms-version=2026-10-01", "chaekmeokja.app.privacy-version=2026-10-01");

	@Test
	@DisplayName("AUTH-05 V1 ai-processing-version이 빈 값인 설정으로 AppVersionProperties를 묶으면 → 검증 오류로 기동 실패 / 대조군: 값이 있으면 기동")
	void blankAiProcessingVersionFailsStartup() {
		runner.withPropertyValues("chaekmeokja.app.ai-processing-version=").run(context -> {
			assertThat(context).hasFailed();
			assertThat(context.getStartupFailure()).hasRootCauseInstanceOf(BindValidationException.class)
				.rootCause()
				.hasMessageContaining("aiProcessingVersion");
		});

		runner.withPropertyValues("chaekmeokja.app.ai-processing-version=2026-11-13")
			.run(context -> assertThat(context).hasNotFailed());
	}

	@Configuration(proxyBeanMethods = false)
	@EnableConfigurationProperties(AppVersionProperties.class)
	static class Bind {

	}

}
