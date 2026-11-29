package com.chaekmeokja.highlight.application;

import java.time.Instant;
import java.util.List;

import com.chaekmeokja.highlight.HighlightActions.HighlightAction;

import org.jspecify.annotations.Nullable;

/**
 * 문장 하나(MY-03). 목록 항목 모양에 더한다.
 *
 * @param originalText 원문. 직접 입력이면 {@code null}
 * @param editMethod {@code null}·{@code manual}·{@code ai}
 * @param photoId 사진의 공개 ID(ph_…)
 * @param actions 이 문장이 출처인 저장한 해보기
 * @param feeling 내 감상(SEO-206). 남기지 않았으면 {@code null}
 */
public record HighlightDetail(String id, String text, int sentenceCount, HighlightItem.@Nullable BookLabel book, @Nullable Integer page,
		String markType, Instant savedAt, @Nullable String originalText, @Nullable String editMethod, @Nullable String photoId,
		List<HighlightAction> actions, @Nullable HighlightFeeling feeling) {

	static HighlightDetail of(HighlightItem item, String originalText, String editMethod, String photoId,
			List<HighlightAction> actions, HighlightFeeling feeling) {
		return new HighlightDetail(item.id(), item.text(), item.sentenceCount(), item.book(), item.page(),
				item.markType(), item.savedAt(), originalText, editMethod, photoId, actions, feeling);
	}

}
