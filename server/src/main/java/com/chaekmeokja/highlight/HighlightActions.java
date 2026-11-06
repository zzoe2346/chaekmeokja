package com.chaekmeokja.highlight;

import java.util.List;

/**
 * 문장 상세에 보이는 "이 문장에서 나온 해보기"(MY-03). action이 구현한다. action이 이미 highlight를 부르므로 highlight가 action을 부르면
 * 순환이라, 받는 쪽인 highlight가 인터페이스를 둔다(spec Decisions "모듈 순환 피하기").
 */
public interface HighlightActions {

	/** 이 문장이 출처인 그 사용자의 저장한 해보기({@code todo}·{@code done}, 지운 것 빼고), {@code saved_at} 내림차순 */
	List<HighlightAction> forHighlight(long userId, long highlightId);

	/**
	 * 해보기 한 줄.
	 *
	 * @param id ac_…
	 * @param status {@code todo}·{@code done}
	 */
	record HighlightAction(String id, String content, String status) {
	}

}
