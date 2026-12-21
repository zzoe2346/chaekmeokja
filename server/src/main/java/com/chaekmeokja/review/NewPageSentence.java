package com.chaekmeokja.review;

import org.jspecify.annotations.Nullable;

/**
 * 서버가 직접 넣는 페이지 문장 한 줄(온보딩 예시). 보통은 워커가 쓴다(ADR 0012).
 *
 * @param idx 0부터
 * @param bboxJson 사진 위 위치(JSON 그대로). 없으면 {@code null}
 * @param llmRank 추천 순위(1이 먼저). 없으면 {@code null}
 * @param llmPromptVersion 순위를 고른 프롬프트 버전. 없으면 {@code null}
 * @param markType {@code highlighter}·{@code underline}. 표시가 없으면 아래 둘과 함께 {@code null}
 * @param markGroup 같은 표시 묶음
 * @param markDetectedBy {@code opencv}·{@code llm}
 */
public record NewPageSentence(
        int idx,
        String text,
        @Nullable String bboxJson,
        @Nullable Integer llmRank,
        @Nullable String llmPromptVersion,
        @Nullable String markType,
        @Nullable Integer markGroup,
        @Nullable String markDetectedBy) {}
