package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;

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
 * 기본 설정에서 세션당 LLM 호출은 실패를 포함해 3번이다(docs/work/2026-11-13-action-cost-guard/spec.md "정책 값", P-ACT-04).
 * 정책 값을 테스트 설정으로 고정하지 않는다(기본 설정 그대로). 호출 수는 가짜 LLM이 받은 횟수와
 * {@code llm_calls_used}({@link ActionRows})로 본다.
 */
class Act01LlmCallCapThreeTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-01 V4 기본 설정, LLM이 계속 실패 → 제안 요청 3번은 LLM을 부르고 503, 네 번째는 LLM을 부르지 않고 503, llm_calls_used 3 / 대조: 두 번 실패 뒤 세 번째 성공 → 200")
	void threeCallsPerSession() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);

		Completed failing = SuggestSetup.standard(user, worker, "세 번 실패하는 책");
		llm().failAlways();
		for (int n = 1; n <= 3; n++) {
			expectError(SuggestRequests.suggest(user, failing.sessionId()), 503, "ACTION_UNAVAILABLE");
			assertThat(llm().calls()).isEqualTo(n);
		}
		expectError(SuggestRequests.suggest(user, failing.sessionId()), 503, "ACTION_UNAVAILABLE");
		assertThat(llm().calls()).isEqualTo(3);
		assertThat(rows.state(failing.sessionId()).llmCallsUsed()).isEqualTo(3);

		// 대조: 두 번 실패한 뒤 세 번째는 부르고, 성공하면 200
		Completed lastChance = SuggestSetup.standard(user, worker, "세 번째에 받는 책");
		int callsBefore = llm().calls();
		llm().failNext();
		llm().failNext();
		llm().answer(Suggestion.of("세 번째에 받은 제안", "S1"));
		expectError(SuggestRequests.suggest(user, lastChance.sessionId()), 503, "ACTION_UNAVAILABLE");
		expectError(SuggestRequests.suggest(user, lastChance.sessionId()), 503, "ACTION_UNAVAILABLE");
		JsonNode third = expectJson(SuggestRequests.suggest(user, lastChance.sessionId()), 200);
		assertThat(SuggestRequests.contents(third)).containsExactly("세 번째에 받은 제안");
		assertThat(llm().calls() - callsBefore).isEqualTo(3);
		assertThat(rows.state(lastChance.sessionId()).llmCallsUsed()).isEqualTo(3);
	}

	@Test
	@DisplayName("ACT-01 V11 기본 설정, 첫 제안 성공(호출 1) → 다시 제안 성공(호출 2, regenerationsLeft 0) / 두 번 실패 뒤 세 번째 성공(호출 3) → 다시 제안 503 ACTION_UNAVAILABLE, LLM 호출 0, llm_calls_used 3")
	void regenerateSuccessCountsTowardCap() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);

		// 첫 제안 성공(호출 1), 다시 제안 성공(호출 2)
		Completed plain = SuggestSetup.standard(user, worker, "제안과 다시 제안을 받는 책");
		int callsBefore = llm().calls();
		llm().answer(Suggestion.of("처음 받은 제안", "S1"));
		expectJson(SuggestRequests.suggest(user, plain.sessionId()), 200);
		assertThat(llm().calls() - callsBefore).isEqualTo(1);
		assertThat(rows.state(plain.sessionId()).llmCallsUsed()).isEqualTo(1);

		llm().answer(Suggestion.of("다시 받은 제안", "S2"));
		JsonNode regenerated = expectJson(RegenerateRequests.regenerate(user, plain.sessionId(), List.of()), 200);
		assertThat(regenerated.get("regenerationsLeft").asInt()).isEqualTo(0);
		assertThat(llm().calls() - callsBefore).isEqualTo(2);
		assertThat(rows.state(plain.sessionId()).llmCallsUsed()).isEqualTo(2);

		// 두 번 실패 뒤 세 번째 성공(호출 3). 다시 제안 성공도 상한에 세므로 남은 호출이 없다
		Completed retried = SuggestSetup.standard(user, worker, "두 번 실패 뒤 받은 책");
		llm().failNext();
		llm().failNext();
		llm().answer(Suggestion.of("세 번째에 받은 제안", "S1"));
		expectError(SuggestRequests.suggest(user, retried.sessionId()), 503, "ACTION_UNAVAILABLE");
		expectError(SuggestRequests.suggest(user, retried.sessionId()), 503, "ACTION_UNAVAILABLE");
		expectJson(SuggestRequests.suggest(user, retried.sessionId()), 200);
		assertThat(rows.state(retried.sessionId()).llmCallsUsed()).isEqualTo(3);
		List<ActionRows.Item> itemsBefore = rows.items(retried.sessionId());
		int callsBeforeRegenerate = llm().calls();

		expectError(RegenerateRequests.regenerate(user, retried.sessionId(), List.of()), 503, "ACTION_UNAVAILABLE");

		assertThat(llm().calls()).isEqualTo(callsBeforeRegenerate);
		assertThat(rows.state(retried.sessionId()).llmCallsUsed()).isEqualTo(3);
		assertThat(rows.state(retried.sessionId()).regenerationsUsed()).isEqualTo(0);
		assertThat(rows.items(retried.sessionId())).isEqualTo(itemsBefore);
	}

}
