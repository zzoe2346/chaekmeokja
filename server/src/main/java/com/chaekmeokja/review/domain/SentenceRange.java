package com.chaekmeokja.review.domain;

/**
 * 한 사진의 페이지 문장 목록에서 {@code start}~{@code end}(둘 다 포함, 0부터). 표시 묶음, 추천, 고른 것이 모두 이 모양이다.
 */
public record SentenceRange(int start, int end) {

    public int size() {
        return end - start + 1;
    }

    public boolean contains(int idx) {
        return start <= idx && idx <= end;
    }

    public boolean within(SentenceRange other) {
        return other.start <= start && end <= other.end;
    }
}
