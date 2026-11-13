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
import org.springframework.test.context.TestPropertySource;

/**
 * 다시 제안도 세션당 LLM 호출 상한을 따른다(docs/work/2026-11-05-action-suggest/spec.md "regenerate"의 검사 순서, P-ACT-04, R2).
 * 다시 제안 횟수(P-ACT-02) 검사가 상한(503)보다 먼저다. 상한에 닿은 상태는 {@link ActionRows#setCounters}로 만든다.
 */
// 이 테스트는 상한에 닿았을 때의 동작을 본다. 정책 값은 고정해 둔다(운영 값은 docs/work/2026-11-13-action-cost-guard).
// 네 클래스가 같은 값이라 컨텍스트 하나를 함께 쓴다. 테스트 DB 연결(상한 100)을 쥐고 있지 않게 쉬는 연결을 남기지 않는다(testing.md Known pitfalls)
@TestPropertySource(properties = { "chaekmeokja.policies.max-regenerations=3",
		"chaekmeokja.policies.action-llm-calls-max=6", "spring.datasource.hikari.maximum-pool-size=2",
		"spring.datasource.hikari.minimum-idle=0", "spring.datasource.hikari.idle-timeout=10000" })
class PAct04RegenerateCapTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	private List<String> suggestThree(TestUser user, Completed s) {
		llm().answer(Suggestion.of("상한 앞의 제안 하나", "S1"), Suggestion.of("상한 앞의 제안 둘", "S2"),
				Suggestion.of("상한 앞의 제안 셋", "S3"));
		return SuggestRequests.suggestionIds(expectJson(SuggestRequests.suggest(user, s.sessionId()), 200));
	}

	@Test
	@DisplayName("ACT-02 P-ACT-04 V60 llm_calls_used = 6인 generated 세션에 다시 제안 → 503 ACTION_UNAVAILABLE, LLM 안 부름, regenerations_used·제안 행 그대로 / regenerations_used = 3이고 llm_calls_used = 6 → 409 REGENERATE_LIMIT")
	void regenerateStopsAtLlmCallCap() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);

		Completed capped = SuggestSetup.standard(user, worker, "호출 상한에 닿은 책");
		List<String> ids = suggestThree(user, capped);
		rows.setCounters(capped.sessionId(), 0, 6);
		List<ActionRows.Item> itemsBefore = rows.items(capped.sessionId());
		int callsBefore = llm().calls();

		expectError(RegenerateRequests.regenerate(user, capped.sessionId(), List.of(ids.get(0))), 503,
				"ACTION_UNAVAILABLE");

		assertThat(llm().calls()).isEqualTo(callsBefore);
		assertThat(rows.state(capped.sessionId()).regenerationsUsed()).isEqualTo(0);
		assertThat(rows.state(capped.sessionId()).llmCallsUsed()).isEqualTo(6);
		assertThat(rows.state(capped.sessionId()).status()).isEqualTo("generated");
		assertThat(rows.items(capped.sessionId())).isEqualTo(itemsBefore);

		// 다시 제안 횟수도 다 썼으면 REGENERATE_LIMIT가 먼저다
		Completed both = SuggestSetup.standard(user, worker, "횟수와 상한을 다 쓴 책");
		suggestThree(user, both);
		rows.setCounters(both.sessionId(), 3, 6);
		int callsBeforeBoth = llm().calls();

		expectError(RegenerateRequests.regenerate(user, both.sessionId(), List.of()), 409, "REGENERATE_LIMIT");

		assertThat(llm().calls()).isEqualTo(callsBeforeBoth);
		assertThat(rows.state(both.sessionId()).regenerationsUsed()).isEqualTo(3);
	}

}
