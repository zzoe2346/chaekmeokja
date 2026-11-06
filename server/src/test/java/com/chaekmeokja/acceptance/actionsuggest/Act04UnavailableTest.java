package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 제안 생성이 실패해도 흐름이 막히지 않는다(docs/work/2026-11-05-action-suggest/spec.md "제안 상태"의 "실패", ACT-04).
 * <p>
 * 제한 시간은 {@code action-llm-timeout}이다. 운영은 10초이고 테스트는 {@link ActionLlmTest#LLM_TIMEOUT_SECONDS}초로 줄였다.
 * 가짜 LLM은 그보다 훨씬 오래 기다리고, 서버는 가짜가 답하기 전에 끊고 답해야 한다.
 */
class Act04UnavailableTest extends ActionLlmTest {

	/** 가짜 LLM이 답하기 전에 기다리는 시간. 제한 시간보다 넉넉히 길다 */
	private static final Duration SLOW_LLM = Duration.ofSeconds(ActionLlmTest.LLM_TIMEOUT_SECONDS + 6L);

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-04 V8 LLM이 제한 시간(action-llm-timeout)을 넘겨 기다림 → 503 ACTION_UNAVAILABLE, 상태 none, 제안 행 0, highlights 그대로 / 다음 요청에서 LLM이 답하면 → 200")
	void timeoutIsUnavailable() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "오래 걸리는 책");
		List<Map<String, Object>> highlightsBefore = rows.highlights(s.sessionId());
		llm().delayNext(SLOW_LLM, Suggestion.of("늦게 온 제안", "S1"));
		llm().answer(Suggestion.of("제때 온 제안", "S1"));

		long started = System.nanoTime();
		expectError(SuggestRequests.suggest(user, s.sessionId()), 503, "ACTION_UNAVAILABLE");
		Duration elapsed = Duration.ofNanos(System.nanoTime() - started);

		// 가짜가 답할 때까지 기다리지 않고 제한 시간에 끊었다
		assertThat(elapsed).isLessThan(SLOW_LLM.minusSeconds(2));
		assertThat(rows.statusOrNone(s.sessionId())).isEqualTo("none");
		assertThat(rows.items(s.sessionId())).isEmpty();
		assertThat(rows.highlights(s.sessionId())).isEqualTo(highlightsBefore);

		// 다음 요청에서 LLM이 답하면 → 200
		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		assertThat(SuggestRequests.contents(body)).containsExactly("제때 온 제안");
		assertThat(rows.state(s.sessionId()).status()).isEqualTo("generated");
		assertThat(llm().calls()).isEqualTo(2);
	}

	@Test
	@DisplayName("ACT-04 V9 LLM이 오류 → 503 ACTION_UNAVAILABLE, 상태 none")
	void errorIsUnavailable() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "오류가 나는 책");
		List<Map<String, Object>> highlightsBefore = rows.highlights(s.sessionId());
		llm().failNext();
		llm().answer(Suggestion.of("다시 받은 제안", "S1"));

		expectError(SuggestRequests.suggest(user, s.sessionId()), 503, "ACTION_UNAVAILABLE");

		assertThat(rows.statusOrNone(s.sessionId())).isEqualTo("none");
		assertThat(rows.items(s.sessionId())).isEmpty();
		assertThat(rows.highlights(s.sessionId())).isEqualTo(highlightsBefore);
		assertThat(llm().calls()).isEqualTo(1);

		// 대조: 실패한 뒤에도 다음 요청은 LLM을 다시 불러 받는다
		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		assertThat(SuggestRequests.contents(body)).containsExactly("다시 받은 제안");
		assertThat(llm().calls()).isEqualTo(2);
	}

}
