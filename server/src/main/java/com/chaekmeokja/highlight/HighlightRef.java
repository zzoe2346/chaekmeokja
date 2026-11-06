package com.chaekmeokja.highlight;

/**
 * 해보기의 출처로 보이는 문장(action).
 *
 * @param id 문장의 내부 ID
 * @param publicId hl_…
 * @param text 고친 글이 있으면 그것
 * @param page 사진의 쪽수, 없으면 {@code null}
 */
public record HighlightRef(long id, String publicId, String text, Integer page) {
}
