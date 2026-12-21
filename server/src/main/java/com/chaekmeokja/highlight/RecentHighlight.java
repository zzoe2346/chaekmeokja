package com.chaekmeokja.highlight;

import org.jspecify.annotations.Nullable;

/**
 * 서재 "최근 문장" 한 줄(LIB-01). 책 제목은 library가 book에서 붙인다.
 *
 * @param id 문장의 내부 ID
 * @param publicId hl_…
 * @param text 고친 글({@code edited_text})이 있으면 그것, 없으면 뽑은 글
 * @param bookId 책의 내부 ID
 * @param page 사진 쪽수. 사진에 쪽수가 없으면 {@code null}
 */
public record RecentHighlight(
        long id,
        String publicId,
        String text,
        long bookId,
        @Nullable Integer page) {}
