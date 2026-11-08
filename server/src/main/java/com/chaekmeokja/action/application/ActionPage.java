package com.chaekmeokja.action.application;

import java.util.List;

import org.jspecify.annotations.Nullable;

/**
 * 해보기 목록 한 쪽(MY-06). 공통 페이지 모양에 {@code counts}를 더한다.
 *
 * @param counts 이 사용자(책을 주면 그 책)의 해볼 것·해본 것 수
 */
public record ActionPage(List<ActionView> items, @Nullable String nextCursor, Counts counts) {

	public record Counts(long todo, long done) {
	}

}
