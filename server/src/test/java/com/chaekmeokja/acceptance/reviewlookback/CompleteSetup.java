package com.chaekmeokja.acceptance.reviewlookback;

import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

/**
 * 완료 테스트의 준비: 사진 한 장을 등록하고 세션을 끝내({@code reviewing}) 워커가 그 사진을 표준 사진으로 만든 상태
 * (docs/work/2026-11-05-review-look-back/spec.md "Verify" 머리말의 "표준 사진").
 */
final class CompleteSetup {

	private CompleteSetup() {
	}

	/** 세션과 그 세션의 사진 한 장 */
	record Reviewing(String sessionId, String photoId) {
	}

	/** 이 제목의 책으로 세션을 시작해 사진 한 장을 등록하고 끝낸 뒤, 그 사진을 표준 사진({@code ready})으로 */
	static Reviewing standard(TestUser user, WorkerResults worker, String bookTitle) {
		String sessionId = MoreSessions.startSession(user, bookTitle);
		String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
		ReviewSetup.endSession(user, sessionId);
		worker.standardPhoto(photoId);
		return new Reviewing(sessionId, photoId);
	}

}
