package com.chaekmeokja.highlight;

/**
 * 문장 하나의 보여 줄 글(action의 해보기 제안 입력).
 *
 * @param id 문장의 내부 ID
 * @param publicId hl_…
 * @param text 고친 글({@code edited_text})이 있으면 그것, 없으면 뽑은 글
 */
public record HighlightText(long id, String publicId, String text) {
}
