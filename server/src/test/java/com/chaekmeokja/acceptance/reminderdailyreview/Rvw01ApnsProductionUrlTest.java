package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.ApnsProductionTest;
import com.chaekmeokja.acceptance.support.ApnsSettings;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import org.springframework.core.env.Environment;

/**
 * RVW-01 {@code APNS_ENVIRONMENT=production}이면 서버가 운영 APNs 주소로 보낸다(docs/work/2026-11-06-reminder-daily-review/spec.md
 * "APNs 연결"). 실제 애플로는 보낼 수 없어 서버가 고른 주소를 설정 빈에서 읽는다({@link ApnsSettings}). 대조("그 밖 → sandbox")는 설정이 다른
 * 컨텍스트라 {@link Rvw01ApnsSandboxUrlTest}에 있다.
 */
class Rvw01ApnsProductionUrlTest extends ApnsProductionTest {

	@Autowired
	private ApplicationContext context;

	@Autowired
	private Environment environment;

	@Test
	@DisplayName("RVW-01 V39 APNS_ENVIRONMENT=production → base-url https://api.push.apple.com")
	void productionEnvironmentUsesProductionHost() {
		// 준비: 이 컨텍스트는 주소를 따로 주지 않고 환경만 준다
		assertThat(environment.getProperty("chaekmeokja.push.apns.base-url")).isEmpty();
		assertThat(environment.getProperty("APNS_ENVIRONMENT")).isEqualTo("production");
		assertThat(new ApnsSettings(context).baseUrl()).isEqualTo("https://api.push.apple.com");
	}

}
