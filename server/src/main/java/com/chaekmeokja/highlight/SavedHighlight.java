package com.chaekmeokja.highlight;

/**
 * 만든 문장 한 줄의 ID와 확정 여부.
 *
 * @param id 내부 ID(이벤트에 싣는다)
 * @param publicId 공개 ID(hl_…, 응답에 싣는다)
 * @param sentenceCount 범위의 문장 수, 직접 입력은 1
 * @param confirmed {@code confirmed}면 {@code true}, {@code dismissed}면 {@code false}
 */
public record SavedHighlight(long id, String publicId, int sentenceCount, boolean confirmed) {
}
