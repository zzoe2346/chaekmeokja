package com.chaekmeokja.highlight.application;

/**
 * AI로 고치기 결과(MY-05). 저장하지 않는다.
 *
 * @param suggestedText 고친 글. 버렸거나 같으면 지금 글
 * @param changed 지금 글과 다른 고친 글을 주면 참
 * @param promptVersion 프롬프트 판
 */
public record AiCorrection(String suggestedText, boolean changed, String promptVersion) {
}
