package com.chaekmeokja.highlight;

/**
 * 만들 문장 한 줄(HIGHLIGHTS). 사용자·세션·사진은 내부 ID 값으로 가리킨다.
 *
 * @param start 직접 입력이면 {@code null}
 * @param end 직접 입력이면 {@code null}
 * @param sentenceCount 범위의 문장 수, 직접 입력은 1
 * @param markType {@code highlighter}·{@code underline}·{@code none}·{@code manual}
 * @param detectedBy {@code opencv}·{@code llm}·{@code user}
 * @param reviewStatus {@code confirmed}·{@code dismissed}
 */
public record NewHighlight(
        long userId,
        long sessionId,
        long imageId,
        Integer start,
        Integer end,
        int sentenceCount,
        String text,
        String markType,
        String detectedBy,
        String reviewStatus) {}
