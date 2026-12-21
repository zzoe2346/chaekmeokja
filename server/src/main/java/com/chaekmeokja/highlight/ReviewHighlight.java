package com.chaekmeokja.highlight;

import java.time.Instant;

/**
 * 오늘의 복습 카드·푸시에 쓰는 문장 하나(reminder·library).
 *
 * @param id 내부 ID
 * @param publicId hl_…
 * @param text 보일 글(고친 글이 있으면 그것). 자르지 않는다
 * @param bookId 책의 내부 ID
 * @param page 쪽수, 없으면 {@code null}
 * @param createdAt 남긴 시각
 * @param active {@code confirmed}이고 지우지 않았는지. 아니면 그날 복습은 없다
 */
public record ReviewHighlight(
        long id, String publicId, String text, long bookId, Integer page, Instant createdAt, boolean active) {}
