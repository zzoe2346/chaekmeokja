package com.chaekmeokja.acceptance.sessioncapture;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * SES-02 읽는 중에 사진 수와 읽은 시간. 독서 중 화면의 사진 수는 앱이 직접 세고(셔터 즉시), 시간은 앱이 {@code startedAt}으로
 * 계산한다(docs/dev/api/session-capture.md "독서 중에는 분석 결과를 기다리지 않습니다"). 서버는 앱을 다시 열었을 때 이어 갈
 * 값을 준다: 등록한 사진 수와 바뀌지 않는 시작 시각.
 */
class Ses02ReadingProgressTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("SES-02 사진을 1장, 2장 등록할 때마다 → GET /sessions/{id}의 photoCount가 1, 2(파일을 올리기 전에도 센다)")
	void photoCountGrowsOnRegistration() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));

		Sessions.registerPhoto(user, sessionId, 1);
		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(1);

		Sessions.registerPhoto(user, sessionId, 2);
		assertThat(Sessions.get(user, sessionId).get("photoCount").asInt()).isEqualTo(2);
	}

	@Tag("pending")
	@Test
	@DisplayName("SES-02 40분 읽고 사진을 찍은 뒤 다시 부르면 → startedAt은 시작 시각 그대로, status open, readSeconds null(앱이 startedAt으로 계산)")
	void startedAtStaysForTimer() {
		TestUser user = signUp();
		Instant startedAt = clock().now();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		clock().advance(Duration.ofMinutes(40));
		Sessions.registerPhoto(user, sessionId, 1);

		JsonNode session = Sessions.get(user, sessionId);

		assertThat(Instant.parse(session.get("startedAt").asString())).isEqualTo(startedAt);
		assertThat(session.get("status").asString()).isEqualTo("open");
		assertThat(session.get("readSeconds").isNull()).isTrue();
	}

}
