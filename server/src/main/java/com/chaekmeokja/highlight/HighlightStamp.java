package com.chaekmeokja.highlight;

import java.time.Instant;
import org.jspecify.annotations.Nullable;

/**
 * 남긴 문장 하나의 책·시각·울림(기록 탭의 달별 기록). 본문은 담지 않는다.
 *
 * @param bookId 책 내부 ID
 * @param createdAt 남긴 시각
 * @param rating 울림 단계 1~5. 남기지 않았으면 null
 */
public record HighlightStamp(
        long bookId, Instant createdAt, @Nullable Integer rating) {}
