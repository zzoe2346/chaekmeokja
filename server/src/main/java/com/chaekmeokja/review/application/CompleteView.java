package com.chaekmeokja.review.application;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * 되짚어 보기 완료 응답.
 *
 * @param savedCount 확정한 문장 수(묶음은 1, P-REV-06)
 * @param sentenceCount 확정한 문장들의 문장 수 합(직접 입력은 1)
 * @param highlightIds 확정한 문장의 공개 ID(hl_…), {@code shotOrder} → {@code start} 순, 직접 입력은 그 사진의 끝
 * @param next 늘 {@code summary}. 해보기를 뺀 뒤에도 2.2.0 이하 앱이 꼭 있어야 하는 칸으로 읽는다(없으면 마치기가 실패한다).
 *        이 칸 없이 저장된 멱등 응답을 다시 읽어도 {@code summary}다. 최소 지원 버전을 2.3.0 이상으로 올리면 지운다
 */
public record CompleteView(
        int savedCount,
        int sentenceCount,
        List<String> highlightIds,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable String next) {

    public static final String NEXT_SUMMARY = "summary";

    public CompleteView {
        next = NEXT_SUMMARY;
    }

    public CompleteView(int savedCount, int sentenceCount, List<String> highlightIds) {
        this(savedCount, sentenceCount, highlightIds, NEXT_SUMMARY);
    }
}
