package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.ApnsOtherEnvironmentTest;
import com.chaekmeokja.acceptance.support.ApnsSettings;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import org.springframework.core.env.Environment;

/**
 * RVW-01 {@code APNS_ENVIRONMENT}가 {@code production}이 아니면 sandbox 주소로 보낸다(docs/work/2026-11-06-reminder-daily-review/spec.md
 * "APNs 연결"). {@link Rvw01ApnsProductionUrlTest}의 대조다. 환경 값은 {@link ApnsOtherEnvironmentTest#ENVIRONMENT}.
 */
class Rvw01ApnsSandboxUrlTest extends ApnsOtherEnvironmentTest {

	@Autowired
	private ApplicationContext context;

	@Autowired
	private Environment environment;

	@Test
	@DisplayName("RVW-01 V39 APNS_ENVIRONMENT가 production이 아님(staging) → base-url https://api.sandbox.push.apple.com")
	void otherEnvironmentUsesSandboxHost() {
		// 준비: 이 컨텍스트는 주소를 따로 주지 않고 환경만 준다
		assertThat(environment.getProperty("chaekmeokja.push.apns.base-url")).isEmpty();
		assertThat(environment.getProperty("APNS_ENVIRONMENT")).isEqualTo(ApnsOtherEnvironmentTest.ENVIRONMENT);
		assertThat(new ApnsSettings(context).baseUrl()).isEqualTo("https://api.sandbox.push.apple.com");
	}

}
