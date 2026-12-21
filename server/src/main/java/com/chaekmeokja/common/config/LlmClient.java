package com.chaekmeokja.common.config;

import com.anthropic.client.AnthropicClient;
import com.anthropic.client.okhttp.AnthropicOkHttpClient;
import java.time.Duration;
import java.util.Optional;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.stereotype.Component;

/**
 * Anthropic 공식 Java SDK 클라이언트 하나. AI로 고치기(highlight)가 쓴다. SDK 재시도는 0번이고, 제한 시간은
 * 부르는 쪽이 정한다. 키가 비면 클라이언트를 만들지 않는다.
 */
@Component
public class LlmClient implements DisposableBean {

    private final AnthropicClient client;

    LlmClient(LlmProperties properties) {
        this.client = properties.apiKey().isBlank()
                ? null
                : AnthropicOkHttpClient.builder()
                        .apiKey(properties.apiKey())
                        .baseUrl(properties.baseUrl())
                        .maxRetries(0)
                        .build();
    }

    /** 이 제한 시간으로 부르는 클라이언트. 키가 비면 빈 값 */
    public Optional<AnthropicClient> withTimeout(Duration timeout) {
        return Optional.ofNullable(client).map(c -> c.withOptions(o -> o.timeout(timeout)));
    }

    @Override
    public void destroy() {
        if (client != null) {
            client.close();
        }
    }
}
