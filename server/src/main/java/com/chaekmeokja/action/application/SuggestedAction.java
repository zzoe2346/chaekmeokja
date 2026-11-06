package com.chaekmeokja.action.application;

import java.util.List;

/**
 * LLM이 낸 제안 하나(검증 전).
 *
 * @param content 해볼 일 문구
 * @param sources 근거 문장 번호({@code "S1"} 같은 것)
 */
public record SuggestedAction(String content, List<String> sources) {
}
