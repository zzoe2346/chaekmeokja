package com.chaekmeokja.review.application;

import java.util.List;

/**
 * 되짚어 보기 조회의 모양(spec "GET /sessions/{sessionId}/review").
 *
 * @param pollAfterMs {@code queued}·{@code processing} 사진이 있을 때만, 없으면 {@code null}
 */
public record ReviewView(String sessionId, String status, Progress progress, Integer pollAfterMs,
		List<Photo> photos) {

	/** @param ready 분석이 끝난({@code ready}·{@code low_ocr}·{@code failed}) 사진 수 */
	public record Progress(int total, int ready) {
	}

	/**
	 * @param pageNumber 없으면 {@code null}
	 * @param draft 저장한 선택, 없으면 {@code null}
	 */
	public record Photo(String photoId, int shotOrder, Integer pageNumber, String status, int sentenceCount,
			int otherSentenceCount, List<Marked> marked, List<Recommended> recommended, DraftView draft) {
	}

	public record Marked(int start, int end, String text, String markType) {
	}

	public record Recommended(int start, int end, String text) {
	}

}
