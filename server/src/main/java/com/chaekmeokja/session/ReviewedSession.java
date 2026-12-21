package com.chaekmeokja.session;

/**
 * 오늘의 독서 요약이 보는 세션(review). 다른 모듈은 세션을 내부 ID로 가리킨다.
 *
 * @param id 세션의 내부 ID
 * @param bookId 세션의 책 내부 ID. 책 없는 세션(서랍)이면 {@code null}
 * @param status {@code open}·{@code reviewing}·{@code done}
 * @param reviewCompleted 되짚어 보기를 마쳤는지({@code review_completed_at} 있음)
 * @param readSeconds 읽은 시간(초). 열린 세션은 {@code null}
 * @param photoCount 세션의 사진 수
 * @param scan 스캔(사진만 찍기) 세션인지
 */
public record ReviewedSession(
        long id,
        String publicId,
        Long bookId,
        String status,
        boolean reviewCompleted,
        Long readSeconds,
        int photoCount,
        boolean scan) {}
