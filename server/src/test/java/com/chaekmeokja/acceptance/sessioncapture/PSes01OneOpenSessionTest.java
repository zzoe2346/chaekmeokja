package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.stream.IntStream;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * P-SES-01 동시에 열 수 있는 세션은 사용자당 1개. 화면에서는 생기지 않지만 기기 두 대처럼 시작 요청이 겹칠 수 있어서
 * 서버가 막는다. 요청을 스레드 여러 개에서 한꺼번에 보내 실제로 겹치게 한다(검토표 "코드까지 읽을 테스트").
 */
class PSes01OneOpenSessionTest extends AcceptanceTest {

	private static final int DEVICES = 5;

	@Tag("pending")
	@Test
	@DisplayName("P-SES-01 서로 다른 책 5권으로 시작 요청이 동시에 오면 → 201 하나, 나머지 4개는 409 SESSION_ALREADY_OPEN이고 details는 만들어진 세션")
	void concurrentStartsOpenOnlyOne() {
		TestUser user = signUp();
		List<String> books = IntStream.range(0, DEVICES).mapToObj(i -> Books.add(user, "책 " + i, null)).toList();

		List<ApiResponse> responses = Concurrently.run(DEVICES, i -> ApiResponse.of(Capture.start(user, books.get(i))));

		List<ApiResponse> created = responses.stream().filter(r -> r.status() == 201).toList();
		assertThat(created).hasSize(1);
		JsonNode session = created.get(0).body();
		List<ApiResponse> rejected = responses.stream().filter(r -> r.status() != 201).toList();
		assertThat(rejected).hasSize(DEVICES - 1);
		assertThat(rejected).allSatisfy(r -> {
			assertThat(r.status()).isEqualTo(409);
			assertThat(r.body().get("code").asString()).isEqualTo("SESSION_ALREADY_OPEN");
			assertThat(r.body().get("details").get("sessionId").asString()).isEqualTo(session.get("id").asString());
			assertThat(r.body().get("details").get("bookId").asString()).isEqualTo(session.get("bookId").asString());
		});
	}

	@Tag("pending")
	@Test
	@DisplayName("P-SES-01 같은 책으로 시작 요청이 동시에 오면 → 201 하나, 나머지 4개와 그 뒤 시작도 409 SESSION_ALREADY_OPEN이고 details.sessionId는 그 세션")
	void concurrentStartsOnSameBookOpenOnlyOne() {
		TestUser user = signUp();
		String bookId = Books.add(user, "같은 책", null);

		List<ApiResponse> responses = Concurrently.run(DEVICES, i -> ApiResponse.of(Capture.start(user, bookId)));

		List<String> created = responses.stream()
			.filter(r -> r.status() == 201)
			.map(r -> r.body().get("id").asString())
			.toList();
		assertThat(created).hasSize(1);
		assertThat(responses.stream().filter(r -> r.status() != 201)).hasSize(DEVICES - 1).allSatisfy(r -> {
			assertThat(r.status()).isEqualTo(409);
			assertThat(r.body().get("code").asString()).isEqualTo("SESSION_ALREADY_OPEN");
			assertThat(r.body().get("details").get("sessionId").asString()).isEqualTo(created.get(0));
		});
		JsonNode error = expectError(Capture.start(user, bookId), 409, "SESSION_ALREADY_OPEN");
		assertThat(error.get("details").get("sessionId").asString()).isEqualTo(created.get(0));
	}

	@Tag("pending")
	@Test
	@DisplayName("P-SES-01 세션 하나는 사용자마다 따로 → 다른 사용자가 읽는 중이어도 내 시작은 201")
	void limitIsPerUser() {
		TestUser reading = signUp();
		TestUser me = signUp();
		Sessions.start(reading, Books.add(reading, "남이 읽는 책", null));

		assertThat(Sessions.start(me, Books.add(me, "내 책", null))).startsWith("se_");
	}

}
