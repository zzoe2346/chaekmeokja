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
 * 기본 설정에서 다시 제안은 세션당 1회다(docs/work/2026-11-13-action-cost-guard/spec.md "정책 값", P-ACT-02).
 * 정책 값을 테스트 설정으로 고정하지 않는다(기본 설정 그대로).
 */
class Act02RegenerateOnceTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-02 V3 기본 설정, 제안을 받은 세션에서 다시 제안 → 200 regenerationsLeft 0 / 한 번 더 → 409 REGENERATE_LIMIT, LLM 호출 수 그대로")
	void regenerateOnlyOnce() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "다시 제안을 한 번만 받는 책");
		llm().answer(Suggestion.of("한 번 제안 하나", "S1"), Suggestion.of("한 번 제안 둘", "S2"),
				Suggestion.of("한 번 제안 셋", "S3"));
		expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		llm().answer(Suggestion.of("다시 받은 제안 하나", "S1"), Suggestion.of("다시 받은 제안 둘", "S2"),
				Suggestion.of("다시 받은 제안 셋", "S4"));

		JsonNode first = expectJson(RegenerateRequests.regenerate(user, s.sessionId(), List.of()), 200);
		assertThat(first.get("regenerationsLeft").asInt()).isEqualTo(0);
		int callsAfterFirst = llm().calls();

		expectError(RegenerateRequests.regenerate(user, s.sessionId(), List.of()), 409, "REGENERATE_LIMIT");

		assertThat(llm().calls()).isEqualTo(callsAfterFirst);
		assertThat(rows.state(s.sessionId()).regenerationsUsed()).isEqualTo(1);
	}

}
