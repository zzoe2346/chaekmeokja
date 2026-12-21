package com.chaekmeokja.session.application;

import java.time.Instant;

/**
 * 세션 한 개의 모양.
 *
 * @param bookId 책의 공개 ID(bk_…). 책 없는 세션(서랍)이면 {@code null}
 * @param endedAt 열려 있으면 {@code null}
 * @param endedReason {@code user}·{@code auto}, 열려 있으면 {@code null}
 * @param photoCount 살아 있는 사진 수(다시 찍기로 바뀐 사진은 세지 않는다)
 * @param readSeconds 열려 있으면 {@code null}
 * @param scan 스캔(사진만 찍기) 세션인지. 책 없는 세션은 늘 {@code true}
 */
public record SessionView(
        String id,
        String bookId,
        String status,
        Instant startedAt,
        Instant endedAt,
        String endedReason,
        int photoCount,
        Long readSeconds,
        boolean scan) {}
