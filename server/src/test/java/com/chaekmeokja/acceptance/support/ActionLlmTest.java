package com.chaekmeokja.acceptance.support;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * 해보기 제안 인수 테스트의 바탕. 서버가 부르는 Anthropic API 주소만 {@link FakeActionSuggester}(가짜 HTTP 서버)로 바꾸고 나머지는
 * {@link AcceptanceTest}와 같다. LLM은 바깥 경계라 흉내 내도 된다(docs/dev/testing.md "Mocks and test levels").
 * <p>
 * 설정 네 개를 바꾼다:
 * <ul>
 * <li>{@code chaekmeokja.policies.action-llm-timeout}: 운영 10초를 {@link #LLM_TIMEOUT_SECONDS}초로. 제한 시간을 넘기는 장면(ACT-04)에서
 * 실제로 10초를 기다리지 않으려는 것이다. 가짜는 이 값보다 넉넉히 오래 기다려 "제한 시간을 넘김"의 뜻을 지킨다</li>
 * <li>{@code chaekmeokja.llm.base-url}: 가짜 서버 주소. 실제 Anthropic에 나가지 않는다</li>
 * <li>{@code chaekmeokja.llm.api-key}: 테스트용 값. 빈 값이면 서버가 부르지 않으므로(V58) 무언가를 넣는다. 개발자 환경 변수의 실제 키가 끼지 않게 한다</li>
 * <li>{@code spring.datasource.hikari.maximum-pool-size}: 작게. 설정이 달라 컨텍스트가 하나 더 뜨는데, 캐시된 컨텍스트마다 연결 풀을 잡고 있어
 * 테스트 DB의 연결 수(100)가 모자라지 않게 한다</li>
 * </ul>
 */
public abstract class ActionLlmTest extends AcceptanceTest {

	/** 테스트에서 쓰는 LLM 제한 시간(초) */
	public static final int LLM_TIMEOUT_SECONDS = 3;

	@DynamicPropertySource
	static void llmSettings(DynamicPropertyRegistry registry) {
		registry.add("chaekmeokja.policies.action-llm-timeout", () -> LLM_TIMEOUT_SECONDS + "s");
		registry.add("chaekmeokja.llm.base-url", () -> FakeActionSuggester.shared().baseUrl());
		registry.add("chaekmeokja.llm.api-key", () -> "test-key");
		registry.add("spring.datasource.hikari.maximum-pool-size", () -> "4");
	}

	@LocalServerPort
	private int serverPort;

	@BeforeEach
	void resetLlm() {
		FakeActionSuggester.shared().reset();
		NoRetryApi.useServer(serverPort);
	}

	@AfterEach
	void forgetServer() {
		NoRetryApi.forget();
	}

	/** 서버가 부르는 가짜 LLM */
	protected final FakeActionSuggester llm() {
		return FakeActionSuggester.shared();
	}

}
