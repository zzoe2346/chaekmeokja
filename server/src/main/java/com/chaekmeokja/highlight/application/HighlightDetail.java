package com.chaekmeokja.highlight.application;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * 문장 하나(MY-03). 목록 항목 모양에 더한다.
 *
 * @param originalText 원문. 직접 입력이면 {@code null}
 * @param editMethod {@code null}·{@code manual}·{@code ai}
 * @param photoId 사진의 공개 ID(ph_…)
 * @param feeling 내 감상. 남기지 않았으면 {@code null}
 * @param actions 늘 빈 목록. 해보기를 뺀 뒤에도 2.2.0 이하 앱이 꼭 있어야 하는 칸으로 읽는다(없으면 문장 상세를 못 연다).
 *        최소 지원 버전을 2.3.0 이상으로 올리면 지운다
 */
public record HighlightDetail(
        String id,
        String text,
        int sentenceCount,
        HighlightItem.@Nullable BookLabel book,
        @Nullable Integer page,
        String markType,
        Instant savedAt,
        @Nullable String originalText,
        @Nullable String editMethod,
        @Nullable String photoId,
        @Nullable HighlightFeeling feeling,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable List<String> actions) {

    static HighlightDetail of(
            HighlightItem item, String originalText, String editMethod, String photoId, HighlightFeeling feeling) {
        return new HighlightDetail(
                item.id(),
                item.text(),
                item.sentenceCount(),
                item.book(),
                item.page(),
                item.markType(),
                item.savedAt(),
                originalText,
                editMethod,
                photoId,
                feeling,
                List.of());
    }
}
