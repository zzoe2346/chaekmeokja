package com.chaekmeokja.user.application;

import java.time.LocalTime;
import java.util.List;

import com.chaekmeokja.user.domain.User;

/**
 * {@code GET /me}에 담을 것. 엔티티는 트랜잭션 안에서 읽은 값만 쓴다(api가 이것으로 응답을 만든다).
 */
public record Me(String id, List<String> providers, String emailMasked, boolean reviewEnabled,
		LocalTime reviewNotifyAt, String timeZone, boolean hidePreview, boolean notificationAsked,
		Agreement agreement) {

	/** @param agreement 가장 최근 나이 확인·약관 고지. 아직 거치지 않았으면 {@code null} */
	Me(User user, List<String> providers, Agreement agreement) {
		this(user.publicId(), providers, user.emailMasked(), user.reviewEnabled(), user.reviewNotifyAt(),
				user.timeZone(), user.hidePreview(), user.notificationAsked(), agreement);
	}

}
