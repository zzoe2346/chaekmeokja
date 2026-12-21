package com.chaekmeokja.common.config;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.context.properties.bind.validation.BindValidationException;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Configuration;

/**
 * AI 처리 안내 버전({@code chaekmeokja.app.ai-processing-version})이 설정에 없어도 서버가 뜨고, 약관 버전은 여전히 비면 안 된다. 서버 전체를 띄우지 않고 {@link AppVersionProperties}만
 * 묶어 본다.
 */
class AppVersionPropertiesTwoVersionsTest {

    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withUserConfiguration(Bind.class)
            .withPropertyValues(
                    "chaekmeokja.app.min-supported-version=1.0.0",
                    "chaekmeokja.app.latest-version=1.0.0",
                    "chaekmeokja.app.privacy-version=2026-10-01");

    @Test
    @DisplayName(
            "AUTH-04 V7 ai-processing-version 키가 없는 설정으로 AppVersionProperties를 묶음 → 기동 성공 / 대조군: terms-version이 빈 값 → 검증 오류로 기동 실패")
    void bindsWithoutAiProcessingVersion() {
        runner.withPropertyValues("chaekmeokja.app.terms-version=2026-10-01")
                .run(context -> assertThat(context).hasNotFailed());

        runner.withPropertyValues("chaekmeokja.app.terms-version=").run(context -> {
            assertThat(context).hasFailed();
            assertThat(context.getStartupFailure())
                    .hasRootCauseInstanceOf(BindValidationException.class)
                    .rootCause()
                    .hasMessageContaining("termsVersion");
        });
    }

    @Configuration(proxyBeanMethods = false)
    @EnableConfigurationProperties(AppVersionProperties.class)
    static class Bind {}
}
