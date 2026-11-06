package com.chaekmeokja.highlight;

import java.util.List;

/**
 * AI로 고치기의 맥락 문장(MY-05, spec "POST …/ai-correction" 3). 같은 사진의 페이지 문장은 review가 가지므로 highlight가 두고 review가
 * 구현한다(순환을 피한다).
 */
public interface HighlightContexts {

	/**
	 * 같은 사진 페이지 문장 중 {@code start − n} ~ {@code end + n}의 글, {@code idx} 오름차순. 범위 밖은 자르고 {@code start}~{@code end}는
	 * 뺀다
	 */
	List<String> around(long imageId, int start, int end, int n);

}
