package com.chaekmeokja.highlight.application;

import com.fasterxml.jackson.annotation.JsonInclude;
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
 * @param feeling 감상 요약(울림, 감정). 남기지 않았으면 {@code null}
 * @param feelingNote 한 줄 감상 전부. 문장 탭 한 장씩 보기가 문장 아래에 보인다. 비었으면 칸을 빼고 보낸다(옛 앱의 가짜 본문과 맞게 필수가 아니다)
 */
public record HighlightItem(
        String id,
        String text,
        int sentenceCount,
        @Nullable BookLabel book,
        @Nullable Integer page,
        String markType,
        Instant savedAt,
        @Nullable FeelingBrief feeling,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable String feelingNote) {

    /**
     * 목록에 보이는 감상. 울림과 감정만.
     *
     * @param rating 울림 1~5, 고르지 않았으면 {@code null}
     * @param emotions 고른 감정, 처음 고른 순서
     */
    public record FeelingBrief(@Nullable Integer rating, List<FeelingEmotion> emotions) {}

    /** 문장의 책 */
    public record BookLabel(String id, String title) {}
}
