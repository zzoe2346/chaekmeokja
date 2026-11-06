package com.chaekmeokja.action.infra;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 해보기 제안의 LLM 연결 값({@code chaekmeokja.llm.*}, spec R1). 키가 비면 서버는 뜨고 제안은 503이다.
 *
 * @param apiKey Anthropic API 키({@code ANTHROPIC_API_KEY}). 빈 값이면 호출하지 않는다
 * @param actionModel 제안 모델
 * @param baseUrl Anthropic API 주소. 테스트는 가짜 서버로 바꾼다
 */
@Validated
@ConfigurationProperties("chaekmeokja.llm")
public record LlmProperties(@NotNull String apiKey, @NotBlank String actionModel, @NotBlank String baseUrl) {

	/** API 키가 로그에 찍히지 않게 가린다 */
	@Override
	public String toString() {
		return "LlmProperties[actionModel=" + actionModel + ", baseUrl=" + baseUrl + "]";
	}

}
