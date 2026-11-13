package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * 세션당 LLM 호출 상한(docs/work/2026-11-05-action-suggest/spec.md "제안 상태"의 "상한", P-ACT-04, R2).
 * 실패한 호출도 센다. 상한({@code action-llm-calls-max}, 6)에 닿으면 LLM을 부르지 않고 {@code 503 ACTION_UNAVAILABLE}이다.
 */
// 이 테스트는 상한에 닿았을 때의 동작을 본다. 정책 값은 고정해 둔다(운영 값은 docs/work/2026-11-13-action-cost-guard).
// 네 클래스가 같은 값이라 컨텍스트 하나를 함께 쓴다. 테스트 DB 연결(상한 100)을 쥐고 있지 않게 쉬는 연결을 남기지 않는다(testing.md Known pitfalls)
@TestPropertySource(properties = { "chaekmeokja.policies.max-regenerations=3",
		"chaekmeokja.policies.action-llm-calls-max=6", "spring.datasource.hikari.maximum-pool-size=2",
		"spring.datasource.hikari.minimum-idle=0", "spring.datasource.hikari.idle-timeout=10000" })
class PAct04LlmCallCapTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-01 P-ACT-04 V16 LLM이 계속 실패, 6번 부른 뒤 일곱 번째 → 503, LLM 호출 수 6 그대로 / 다섯 번 실패 뒤 여섯 번째 성공 → 200")
	void llmCallsAreCappedPerSession() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);

		// 계속 실패: 여섯 번은 부르고, 일곱 번째는 부르지 않는다
		Completed failing = SuggestSetup.standard(user, worker, "계속 실패하는 책");
		llm().failAlways();
		for (int n = 1; n <= 6; n++) {
			expectError(SuggestRequests.suggest(user, failing.sessionId()), 503, "ACTION_UNAVAILABLE");
		}
		assertThat(llm().calls()).isEqualTo(6);
		expectError(SuggestRequests.suggest(user, failing.sessionId()), 503, "ACTION_UNAVAILABLE");
		assertThat(llm().calls()).isEqualTo(6);
		assertThat(rows.state(failing.sessionId()).llmCallsUsed()).isEqualTo(6);
		assertThat(rows.items(failing.sessionId())).isEmpty();

		// 대조: 다섯 번 실패한 뒤 여섯 번째는 부르고, 성공하면 200
		Completed lastChance = SuggestSetup.standard(user, worker, "여섯 번째에 받는 책");
		int callsBefore = llm().calls();
		for (int n = 1; n <= 5; n++) {
			llm().failNext();
		}
		llm().answer(Suggestion.of("여섯 번째에 받은 제안", "S1"));
		for (int n = 1; n <= 5; n++) {
			expectError(SuggestRequests.suggest(user, lastChance.sessionId()), 503, "ACTION_UNAVAILABLE");
		}
		JsonNode sixth = expectJson(SuggestRequests.suggest(user, lastChance.sessionId()), 200);
		assertThat(SuggestRequests.contents(sixth)).containsExactly("여섯 번째에 받은 제안");
		assertThat(llm().calls() - callsBefore).isEqualTo(6);
		assertThat(rows.state(lastChance.sessionId()).llmCallsUsed()).isEqualTo(6);
		assertThat(rows.state(lastChance.sessionId()).status()).isEqualTo("generated");
	}

}
