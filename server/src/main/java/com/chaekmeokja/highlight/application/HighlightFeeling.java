package com.chaekmeokja.highlight.application;

import java.time.Instant;
import java.util.List;

import org.jspecify.annotations.Nullable;

/**
 * 문장 하나의 감상(SEO-206). 문장 상세의 {@code feeling}으로 나간다.
 *
 * @param rating 울림 1~5, 고르지 않았으면 {@code null}
 * @param emotions 고른 감정. 같은 키는 하나, 처음 고른 순서
 * @param memo 한 줄 감상, 없으면 빈 글
 * @param updatedAt 마지막으로 저장한 시각
 */
public record HighlightFeeling(@Nullable Integer rating, List<FeelingEmotion> emotions, String memo,
		Instant updatedAt) {
}
