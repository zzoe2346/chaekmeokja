package com.chaekmeokja.reminder;

import java.util.Optional;

/**
 * 다른 모듈이 오늘의 복습 문장을 읽는 공개 인터페이스. library가 {@code GET /library}의 {@code todayReview}를 채운다(RVW-04).
 */
public interface TodayReviews {

    /**
     * 그 사용자의 현지 오늘 복습. 오늘 행이 없으면 그 자리에서 골라 만든다(예약 작업이 늦었을 때). 같은 날은 몇 번 불러도 같은 행이다.
     * 알림 설정과 상관없다.
     *
     * @return 오늘 문장이 없으면 빈 값: 후보가 없었거나, 오늘 문장을 지웠거나({@code deleted_at}·{@code confirmed}가 아님), 책을 지워
     * 문장이 없어졌거나, 지운 계정이다. 다른 문장으로 바꾸지 않는다(P-RVW-03)
     */
    Optional<TodayReview> today(long userId);
}
