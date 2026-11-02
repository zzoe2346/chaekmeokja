package com.chaekmeokja.user.application;

import java.time.LocalTime;
import java.util.List;

import com.chaekmeokja.user.domain.User;

/**
 * {@code GET /me}에 담을 것. 엔티티는 트랜잭션 안에서 읽은 값만 쓴다(api가 이것으로 응답을 만든다).
 */
public record Me(String id, List<String> providers, String emailMasked, boolean reviewEnabled,
		LocalTime reviewNotifyAt, String timeZone, boolean hidePreview, boolean notificationAsked) {

	Me(User user, List<String> providers) {
		this(user.publicId(), providers, user.emailMasked(), user.reviewEnabled(), user.reviewNotifyAt(),
				user.timeZone(), user.hidePreview(), user.notificationAsked());
	}

}
