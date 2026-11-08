package com.chaekmeokja.action.application;

import java.time.Instant;
import java.util.List;

import org.jspecify.annotations.Nullable;

/**
 * 저장한 해보기 하나(spec "GET /actions/{actionId}"). 목록의 항목도 같은 모양이다.
 *
 * @param sources 근거 문장, 근거 순서. 글은 고친 글이 있으면 그것
 */
public record ActionView(String id, String content, String status, Instant savedAt, @Nullable Instant doneAt,
		List<SuggestionsView.Source> sources) {
}
