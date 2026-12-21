package com.chaekmeokja.highlight.application;

import org.jspecify.annotations.Nullable;

/**
 * 연관 있는 문장 한 줄(MY-04).
 *
 * @param score 코사인 점수, 소수 둘째 자리로 반올림
 */
public record SimilarHighlight(
        String id,
        String text,
        @Nullable String bookId,
        @Nullable String bookTitle,
        @Nullable Integer page,
        double score) {

    static SimilarHighlight of(HighlightItem item, double score) {
        HighlightItem.BookLabel book = item.book();
        return new SimilarHighlight(
                item.id(),
                item.text(),
                book == null ? null : book.id(),
                book == null ? null : book.title(),
                item.page(),
                score);
    }
}
