package com.chaekmeokja.common.config;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * LLM 연결 값({@code chaekmeokja.llm.*}). 해보기 제안(action)과 AI로 고치기(highlight)가 같은 Anthropic 클라이언트를 쓴다
 * ({@link LlmClient}). 키가 비면 서버는 뜨고 두 기능은 503이다.
 *
 * @param apiKey Anthropic API 키({@code ANTHROPIC_API_KEY}). 빈 값이면 호출하지 않는다
 * @param actionModel 해보기 제안 모델
 * @param correctionModel AI로 고치기 모델(MY-05)
 * @param baseUrl Anthropic API 주소. 테스트는 가짜 서버로 바꾼다
 */
@Validated
@ConfigurationProperties("chaekmeokja.llm")
public record LlmProperties(@NotNull String apiKey, @NotBlank String actionModel, @NotBlank String correctionModel,
		@NotBlank String baseUrl) {

	/** API 키가 로그에 찍히지 않게 가린다 */
	@Override
	public String toString() {
		return "LlmProperties[actionModel=" + actionModel + ", correctionModel=" + correctionModel + ", baseUrl="
				+ baseUrl + "]";
	}

}
