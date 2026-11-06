package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * CAP-01 같은 세션의 같은 순서 자리에는 살아 있는 사진이 하나다(docs/work/2026-11-05-photo-capture/spec.md
 * "POST /sessions/{sessionId}/photos"의 "한 트랜잭션" 3, 부분 유일 인덱스 {@code (session_id, shot_order)}).
 */
class Cap01SameShotOrderTest extends AcceptanceTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("CAP-01 V15 같은 세션에 다른 키, 같은 shotOrder → 409 INVALID_STATE, photoCount 그대로 / 다른 shotOrder → 201")
	void sameShotOrderIsRejected() {
		TestUser user = signUp();
		String sessionId = SessionRequests.startWithNewBook(user);
		PhotoRows rows = new PhotoRows(dataSource);

		expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(3, 812345)), 201);

		expectError(PhotoRequests.register(user, sessionId, PhotoRequests.body(3, 812345)), 409, "INVALID_STATE");
		assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(1);
		assertThat(rows.countOfSession(sessionId)).isEqualTo(1);

		expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(4, 812345)), 201);
		assertThat(SessionRequests.photoCount(user, sessionId)).isEqualTo(2);
		assertThat(rows.countOfSession(sessionId)).isEqualTo(2);
	}

}
