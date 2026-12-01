package com.chaekmeokja.highlight.application;

import java.time.Instant;
import java.util.List;

import org.jspecify.annotations.Nullable;

/**
 * 내 문장 목록의 한 줄(MY-01).
 *
 * @param id hl_…
 * @param text 고친 글이 있으면 그것
 * @param page 사진의 쪽수, 없으면 {@code null}
 * @param savedAt 남긴 시각({@code created_at})
 * @param feeling 감상 요약(울림, 감정). 남기지 않았으면 {@code null}. 한 줄 감상은 상세에만 있다
 */
public record HighlightItem(String id, String text, int sentenceCount, @Nullable BookLabel book, @Nullable Integer page,
		String markType, Instant savedAt, @Nullable FeelingBrief feeling) {

	/**
	 * 목록에 보이는 감상(SEO-256). 울림과 감정만.
	 *
	 * @param rating 울림 1~5, 고르지 않았으면 {@code null}
	 * @param emotions 고른 감정, 처음 고른 순서
	 */
	public record FeelingBrief(@Nullable Integer rating, List<FeelingEmotion> emotions) {
	}

	/** 문장의 책 */
	public record BookLabel(String id, String title) {
	}

}
