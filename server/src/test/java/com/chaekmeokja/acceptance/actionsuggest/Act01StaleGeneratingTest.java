package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.concurrent.CompletableFuture;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Hold;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestClock;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 멈춘 생성은 다음 요청이 가져간다(docs/work/2026-11-05-action-suggest/spec.md "제안 상태"의 선점·저장, R3).
 * 오래됐는지는 서버 시계({@link TestClock})로 {@code generating_started_at <= 지금 − action-generating-stale-after}(30초)를 본다.
 * 저장은 자기 시도 번호({@code attempt})일 때만 한다.
 */
class Act01StaleGeneratingTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-01 V14 generating(attempt 1)인 채로 31초 지남 → 다음 요청이 가져가 200, attempt 2 / 정확히 30초 → 가져감(<=) / 29초면 → 409 SUGGESTION_IN_PROGRESS")
	void staleGeneratingIsTakenOver() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);
		Completed thirty = SuggestSetup.standard(user, worker, "30초 멈춘 책");
		Completed thirtyOne = SuggestSetup.standard(user, worker, "31초 멈춘 책");
		// 두 세션 모두 지금(TestClock.START) 시도 1이 LLM을 부르다 멈췄다
		rows.insertStuckGenerating(thirty.sessionId(), 1, clock().now(), 1);
		rows.insertStuckGenerating(thirtyOne.sessionId(), 1, clock().now(), 1);
		llm().answer(Suggestion.of("가져가서 받은 제안", "S1"));

		// 29초: 아직 그 요청의 몫이다
		clock().advance(Duration.ofSeconds(29));
		expectError(SuggestRequests.suggest(user, thirty.sessionId()), 409, "SUGGESTION_IN_PROGRESS");
		assertThat(rows.state(thirty.sessionId()).status()).isEqualTo("generating");
		assertThat(rows.state(thirty.sessionId()).attempt()).isEqualTo(1);
		assertThat(rows.items(thirty.sessionId())).isEmpty();
		assertThat(llm().calls()).isEqualTo(0);

		// 정확히 30초: 가져간다(<=)
		clock().advance(Duration.ofSeconds(1));
		JsonNode atThirty = expectJson(SuggestRequests.suggest(user, thirty.sessionId()), 200);
		assertThat(SuggestRequests.contents(atThirty)).containsExactly("가져가서 받은 제안");
		assertThat(rows.state(thirty.sessionId()).status()).isEqualTo("generated");
		assertThat(rows.state(thirty.sessionId()).attempt()).isEqualTo(2);
		assertThat(llm().calls()).isEqualTo(1);

		// 31초: 가져간다
		clock().advance(Duration.ofSeconds(1));
		JsonNode atThirtyOne = expectJson(SuggestRequests.suggest(user, thirtyOne.sessionId()), 200);
		assertThat(SuggestRequests.contents(atThirtyOne)).containsExactly("가져가서 받은 제안");
		assertThat(rows.state(thirtyOne.sessionId()).status()).isEqualTo("generated");
		assertThat(rows.state(thirtyOne.sessionId()).attempt()).isEqualTo(2);
		assertThat(rows.items(thirtyOne.sessionId(), "proposed")).hasSize(1);
		assertThat(llm().calls()).isEqualTo(2);
	}

	@Test
	@DisplayName("ACT-01 V15 시도 1의 LLM이 늦게 답하고 그사이 시도 2가 저장을 마침 → 시도 1의 제안은 남지 않음, proposed 행은 시도 2 것뿐(최대 3), 시도 1 요청은 500이 아님(200 저장된 제안 또는 409)")
	void lateFirstAttemptDoesNotSave() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "늦게 깨어난 책");
		Hold first = llm().holdNext(Suggestion.of("시도 1의 제안 1", "S1"), Suggestion.of("시도 1의 제안 2", "S2"),
				Suggestion.of("시도 1의 제안 3", "S3"));
		llm().answer(Suggestion.of("시도 2의 제안 1", "S1"), Suggestion.of("시도 2의 제안 2", "S2", "S3"),
				Suggestion.of("시도 2의 제안 3", "S4"));

		// 시도 1: LLM에서 붙잡혀 있다
		CompletableFuture<ApiResponse> attemptOne = CompletableFuture
			.supplyAsync(() -> ApiResponse.of(SuggestRequests.suggest(user, s.sessionId())));
		first.awaitEntered();
		assertThat(rows.state(s.sessionId()).attempt()).isEqualTo(1);

		// 시도 1이 오래됐다고 볼 만큼 지나 시도 2가 가져가 저장을 마친다
		clock().advance(Duration.ofSeconds(31));
		JsonNode attemptTwo = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		assertThat(SuggestRequests.contents(attemptTwo)).containsExactly("시도 2의 제안 1", "시도 2의 제안 2", "시도 2의 제안 3");
		List<String> attemptTwoIds = SuggestRequests.suggestionIds(attemptTwo);

		// 시도 1의 LLM이 늦게 답한다
		first.release();
		ApiResponse late = attemptOne.join();

		assertThat(late.status()).isIn(200, 409);
		if (late.status() == 200) {
			assertThat(SuggestRequests.suggestionIds(late.body())).containsExactlyElementsOf(attemptTwoIds);
		}
		else {
			assertThat(late.body().get("code").asString()).isEqualTo("SUGGESTION_IN_PROGRESS");
		}
		List<ActionRows.Item> proposed = rows.items(s.sessionId(), "proposed");
		assertThat(proposed).extracting(ActionRows.Item::publicId).containsExactlyElementsOf(attemptTwoIds);
		assertThat(rows.items(s.sessionId())).extracting(ActionRows.Item::content)
			.containsExactly("시도 2의 제안 1", "시도 2의 제안 2", "시도 2의 제안 3");
		assertThat(rows.state(s.sessionId()).status()).isEqualTo("generated");
		assertThat(rows.state(s.sessionId()).attempt()).isEqualTo(2);
		assertThat(llm().calls()).isEqualTo(2);
	}

}
