package com.chaekmeokja.session.api;

import java.time.Instant;

import com.chaekmeokja.session.application.SessionView;

/**
 * 세션 한 개의 모양(spec "세션 한 개의 모양"). {@code photoCount}는 CAP이 채울 때까지 0이다.
 */
record SessionResponse(String id, String bookId, String status, Instant startedAt, Instant endedAt,
		String endedReason, int photoCount, Long readSeconds) {

	static SessionResponse from(SessionView session) {
		return new SessionResponse(session.id(), session.bookId(), session.status(), session.startedAt(),
				session.endedAt(), session.endedReason(), session.photoCount(), session.readSeconds());
	}

}
