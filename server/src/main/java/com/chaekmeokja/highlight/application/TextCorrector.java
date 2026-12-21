package com.chaekmeokja.highlight.application;

import java.util.List;

/**
 * AI로 고치기의 LLM(MY-05). 구현은 highlight infra의 Anthropic 호출이다. 사용자 ID·이메일·책 제목은 받지 않는다.
 */
public interface TextCorrector {

    /**
     * @param text 지금 보이는 글
     * @param contexts 맥락 문장 글, 페이지 순
     * @return 고친 글. 앞뒤 공백 정리와 검증은 부르는 쪽이 한다
     */
    String correct(String text, List<String> contexts);
}
