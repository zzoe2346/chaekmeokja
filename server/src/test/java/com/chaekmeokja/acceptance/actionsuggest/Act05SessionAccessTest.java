package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.FinishRequests.pick;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.FinishRequests.Suggested;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 남의 세션에 제안·다시 제안·저장·요약(docs/work/2026-11-05-action-suggest/spec.md "Verify" 권한과 로그인, 위험: 권한).
 * 남의 상태 행·제안 행은 {@link ActionRows}로 본다.
 */
class Act05SessionAccessTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-05 V54 (위험: 권한) 남의 세션에 제안·다시 제안·저장·요약 → 404, 남의 상태·행 그대로, LLM 안 부름 / 내 세션 → 200·201")
	void othersSessionsAreHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested s = FinishRequests.suggested(owner, dataSource, llm(), "주인의 세션 책");
		String sessionId = s.sessionId();
		ActionRows.State stateBefore = rows.state(sessionId);
		List<ActionRows.Item> itemsBefore = rows.items(sessionId);
		int callsBefore = llm().calls();

		expectError(SuggestRequests.suggest(stranger, sessionId), 404, "NOT_FOUND");
		expectError(RegenerateRequests.regenerate(stranger, sessionId, List.of(s.ids().get(0))), 404, "NOT_FOUND");
		expectError(FinishRequests.finish(stranger, sessionId, UUID.randomUUID().toString(),
				List.of(pick(s.ids().get(0)))), 404, "NOT_FOUND");
		expectError(SummaryRequests.summary(stranger, sessionId), 404, "NOT_FOUND");

		assertThat(rows.state(sessionId)).isEqualTo(stateBefore);
		assertThat(rows.items(sessionId)).isEqualTo(itemsBefore);
		assertThat(llm().calls()).isEqualTo(callsBefore);

		// 대조: 주인은 200·201
		JsonNode again = expectJson(SuggestRequests.suggest(owner, sessionId), 200);
		assertThat(SuggestRequests.suggestionIds(again)).containsExactlyElementsOf(s.ids());
		llm().answer(Suggestion.of("다시 받은 제안 하나", "S3"), Suggestion.of("다시 받은 제안 둘", "S4"));
		JsonNode regenerated = expectJson(RegenerateRequests.regenerate(owner, sessionId, List.of(s.ids().get(0))),
				200);
		assertThat(SuggestRequests.suggestionIds(regenerated)).contains(s.ids().get(0));
		JsonNode finished = expectJson(FinishRequests.finish(owner, sessionId, UUID.randomUUID().toString(),
				List.of(pick(s.ids().get(0)))), 201);
		assertThat(FinishRequests.actionIds(finished)).containsExactly(s.ids().get(0));
		JsonNode summary = expectJson(SummaryRequests.summary(owner, sessionId), 200);
		assertThat(SummaryRequests.actionIds(summary)).containsExactly(s.ids().get(0));
		assertThat(summary.get("savedCount").asInt()).isEqualTo(4);
	}

}
