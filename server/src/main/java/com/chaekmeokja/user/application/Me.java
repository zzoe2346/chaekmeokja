package com.chaekmeokja.user.application;

import com.chaekmeokja.user.domain.User;
import java.time.LocalTime;
import java.util.List;

/**
 * {@code GET /me}에 담을 것. 엔티티는 트랜잭션 안에서 읽은 값만 쓴다(api가 이것으로 응답을 만든다).
 *
 * @param agreements 가장 최근의 나이 확인·약관 고지 기록. 아직 없으면 {@code null}(AUTH-04)
 */
public record Me(
        String id,
        List<String> providers,
        String emailMasked,
        boolean reviewEnabled,
        LocalTime reviewNotifyAt,
        String timeZone,
        boolean hidePreview,
        boolean notificationAsked,
        Agreements agreements) {

    Me(User user, List<String> providers, Agreements agreements) {
        this(
                user.publicId(),
                providers,
                user.emailMasked(),
                user.reviewEnabled(),
                user.reviewNotifyAt(),
                user.timeZone(),
                user.hidePreview(),
                user.notificationAsked(),
                agreements);
    }
}
