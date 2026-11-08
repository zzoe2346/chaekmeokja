package com.chaekmeokja.highlight.application;

import java.time.Instant;

import org.jspecify.annotations.Nullable;

/**
 * 내 문장 목록의 한 줄(MY-01, spec "GET /highlights").
 *
 * @param id hl_…
 * @param text 고친 글이 있으면 그것
 * @param page 사진의 쪽수, 없으면 {@code null}
 * @param savedAt 남긴 시각({@code created_at})
 */
public record HighlightItem(String id, String text, int sentenceCount, @Nullable BookLabel book, @Nullable Integer page,
		String markType, Instant savedAt) {

	/** 문장의 책 */
	public record BookLabel(String id, String title) {
	}

}
