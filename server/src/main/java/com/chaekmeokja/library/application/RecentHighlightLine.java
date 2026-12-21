package com.chaekmeokja.library.application;

import org.jspecify.annotations.Nullable;

/**
 * 서재 "최근 문장" 한 줄(LIB-01). 어느 책 몇 쪽인지 함께 보인다.
 *
 * @param highlightId hl_…
 * @param text 보일 글
 * @param bookTitle 책 제목
 * @param page 사진 쪽수, 없으면 {@code null}
 */
public record RecentHighlightLine(
        String highlightId,
        String text,
        String bookTitle,
        @Nullable Integer page) {}
