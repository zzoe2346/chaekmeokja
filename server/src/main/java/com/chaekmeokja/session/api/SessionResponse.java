package com.chaekmeokja.session.api;

import java.time.Instant;

import com.chaekmeokja.session.application.SessionView;

import org.jspecify.annotations.Nullable;

/**
 * 세션 한 개의 모양(spec "세션 한 개의 모양"). {@code photoCount}는 살아 있는 사진 수(CAP-01).
 */
record SessionResponse(String id, String bookId, String status, Instant startedAt, @Nullable Instant endedAt,
		@Nullable String endedReason, int photoCount, @Nullable Long readSeconds) {

	static SessionResponse from(SessionView session) {
		return new SessionResponse(session.id(), session.bookId(), session.status(), session.startedAt(),
				session.endedAt(), session.endedReason(), session.photoCount(), session.readSeconds());
	}

}
