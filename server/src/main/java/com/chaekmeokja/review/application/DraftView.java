package com.chaekmeokja.review.application;

import java.time.Instant;
import java.util.List;

/** 사진 한 장의 임시 저장({@code PUT /sessions/{sessionId}/review/photos/{photoId}}의 {@code draft}) */
public record DraftView(List<Range> selections, List<String> manualTexts, boolean skipped, Instant updatedAt) {

	public record Range(int start, int end) {
	}

}
