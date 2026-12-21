package com.chaekmeokja.acceptance.support;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * AI로 고치기 인수 테스트의 바탕. 서버가 부르는 Anthropic API 주소만 {@link FakeTextCorrector}(가짜 HTTP 서버)로 바꾸고 나머지는
 * {@link AcceptanceTest}와 같다. LLM은 바깥 경계라 흉내 내도 된다.
 * <p>
 * 설정 네 개를 바꾼다:
 * <ul>
 * <li>{@code chaekmeokja.policies.ai-correction-timeout}: 운영 10초를 {@link #CORRECTION_TIMEOUT_SECONDS}초로. 제한 시간을 넘기는
 * 장면에서 실제로 10초를 기다리지 않으려는 것이다. 가짜는 이 값보다 넉넉히 오래 기다려 "제한 시간을 넘김"의 뜻을 지킨다</li>
 * <li>{@code chaekmeokja.llm.base-url}: 가짜 서버 주소. 실제 Anthropic에 나가지 않는다</li>
 * <li>{@code chaekmeokja.llm.api-key}: 테스트용 값. 빈 값이면 서버가 부르지 않으므로(V51) 무언가를 넣는다. 개발자 환경 변수의 실제 키가 끼지 않게 한다</li>
 * <li>{@code spring.datasource.hikari.maximum-pool-size}: 작게. 설정이 달라 컨텍스트가 하나 더 뜨는데, 캐시된 컨텍스트마다 연결 풀을 잡고 있어
 * 테스트 DB의 연결 수(100)가 모자라지 않게 한다</li>
 * </ul>
 * 503·429를 기대하는 요청은 {@link NoRetryApi}로 보낸다(기본 클라이언트는 503·429를 받으면 다시 보낸다). 서버 주소는 여기서 알려 준다.
 */
public abstract class TextCorrectorTest extends AcceptanceTest {

    /** 테스트에서 쓰는 AI로 고치기 제한 시간(초) */
    public static final int CORRECTION_TIMEOUT_SECONDS = 3;

    @DynamicPropertySource
    static void correctorSettings(DynamicPropertyRegistry registry) {
        registry.add("chaekmeokja.policies.ai-correction-timeout", () -> CORRECTION_TIMEOUT_SECONDS + "s");
        registry.add(
                "chaekmeokja.llm.base-url", () -> FakeTextCorrector.shared().baseUrl());
        registry.add("chaekmeokja.llm.api-key", () -> "test-key");
        registry.add("spring.datasource.hikari.maximum-pool-size", () -> "4");
    }

    @LocalServerPort
    private int serverPort;

    @BeforeEach
    void resetCorrector() {
        FakeTextCorrector.shared().reset();
        NoRetryApi.useServer(serverPort);
    }

    @AfterEach
    void forgetCorrectorServer() {
        NoRetryApi.forget();
    }

    /** 서버가 부르는 가짜 교정 LLM */
    protected final FakeTextCorrector corrector() {
        return FakeTextCorrector.shared();
    }
}
