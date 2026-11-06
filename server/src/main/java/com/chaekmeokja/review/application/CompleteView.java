package com.chaekmeokja.review.application;

import java.util.List;

/**
 * 되짚어 보기 완료 응답(spec "POST /sessions/{sessionId}/review/complete").
 *
 * @param savedCount 확정한 문장 수(묶음은 1, P-REV-06)
 * @param sentenceCount 확정한 문장들의 문장 수 합(직접 입력은 1)
 * @param highlightIds 확정한 문장의 공개 ID(hl_…), {@code shotOrder} → {@code start} 순, 직접 입력은 그 사진의 끝
 * @param next {@code action}, 0개면 {@code summary}
 */
public record CompleteView(int savedCount, int sentenceCount, List<String> highlightIds, String next) {
}
