package com.chaekmeokja.common.config;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * LLM 연결 값({@code chaekmeokja.llm.*}). AI로 고치기(highlight)가 Anthropic 클라이언트({@link LlmClient})를 쓴다. 키가 비면
 * 서버는 뜨고 AI로 고치기는 503이다.
 *
 * @param apiKey Anthropic API 키({@code ANTHROPIC_API_KEY}). 빈 값이면 호출하지 않는다
 * @param correctionModel AI로 고치기 모델(MY-05)
 * @param baseUrl Anthropic API 주소. 테스트는 가짜 서버로 바꾼다
 */
@Validated
@ConfigurationProperties("chaekmeokja.llm")
public record LlmProperties(
        @NotNull String apiKey,
        @NotBlank String correctionModel,
        @NotBlank String baseUrl) {

    /** API 키가 로그에 찍히지 않게 가린다 */
    @Override
    public String toString() {
        return "LlmProperties[correctionModel=" + correctionModel + ", baseUrl=" + baseUrl + "]";
    }
}
