package com.chaekmeokja.action.application;

import java.util.List;

/**
 * 해보기 제안을 만드는 LLM(spec R1). 운영 구현은 {@code infra.AnthropicActionSuggester}, 인수 테스트는 가짜로 바꾼다.
 * 트랜잭션 밖에서 부른다. 제한 시간은 부른 쪽이 건다.
 */
public interface ActionSuggester {

	/**
	 * @return LLM이 낸 제안. 서버가 검증하기 전 값이라 형식이 틀릴 수 있다
	 * @throws RuntimeException 호출이 실패하면(키 없음, 오류, 읽을 수 없는 응답)
	 */
	List<SuggestedAction> suggest(SuggestionRequest request);

}
