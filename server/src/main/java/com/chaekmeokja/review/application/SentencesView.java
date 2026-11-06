package com.chaekmeokja.review.application;

import java.util.List;

/** 사진 한 장의 페이지 문장 전체(REV-14, spec "GET /photos/{photoId}/sentences") */
public record SentencesView(List<Sentence> sentences) {

	/**
	 * @param marked 표시 묶음에 들었는지
	 * @param recommended 추천(사진당 {@code review-recommended-max}개)인지
	 */
	public record Sentence(int idx, String text, boolean marked, boolean recommended) {
	}

}
