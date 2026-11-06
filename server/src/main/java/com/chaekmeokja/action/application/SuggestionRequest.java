package com.chaekmeokja.action.application;

import java.util.List;

/**
 * LLM에 주는 입력(spec "LLM 입력과 검증"). 문장 글만 담는다. 사용자 ID·이메일·책 제목은 담지 않는다.
 *
 * @param sentences 이 세션의 남긴 문장 글, 순서대로. {@code sentences[i]}가 번호 {@code S(i+1)}이다
 * @param keptContents 다시 제안에서 남긴 제안 문구(겹치지 않게). 첫 제안은 빈 목록
 * @param count 받을 제안 수 상한
 */
public record SuggestionRequest(List<String> sentences, List<String> keptContents, int count) {
}
