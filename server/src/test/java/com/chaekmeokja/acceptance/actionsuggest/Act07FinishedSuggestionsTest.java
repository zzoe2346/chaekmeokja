package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.patch;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Saved;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 마친 세션에서 제안 받기(docs/work/2026-11-05-action-suggest/spec.md "POST /sessions/{sessionId}/action-suggestions"의
 * {@code finished} 줄, ACT-07). 제안마다 {@code result}가 붙고, 지운 해보기는 빠진다.
 */
class Act07FinishedSuggestionsTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	/** 응답의 {@code suggestions[].result}, 나온 순서대로 */
	private static List<String> results(JsonNode body) {
		List<String> results = new ArrayList<>();
		body.get("suggestions").forEach(s -> results.add(s.get("result").asString()));
		return results;
	}

	@Test
	@DisplayName("ACT-07 V35 마친 뒤 제안 받기 → 200 status: finished, 각 제안의 result(todo·dismissed), LLM 안 부름 / 하나를 done으로 바꾼 뒤 → 그 제안 result: done / 하나를 지운 뒤 → 그 제안이 suggestions에서 빠지고 나머지는 그대로")
	void finishedSessionShowsResults() {
		TestUser me = signUp();
		String book = addBook(me, "마친 제안을 다시 보는 책");
		List<String> contents = List.of("저장한 첫째", "저장한 둘째", "넘긴 셋째");
		Saved saved = ActionListRequests.save(me, dataSource, llm(), book, "마친 제안을 다시 보는 책", contents, 2);
		List<String> ids = saved.suggestionIds();
		int callsBefore = llm().calls();

		JsonNode first = expectJson(SuggestRequests.suggest(me, saved.sessionId()), 200);
		assertThat(first.get("status").asString()).isEqualTo("finished");
		assertThat(SuggestRequests.suggestionIds(first)).containsExactlyElementsOf(ids);
		assertThat(SuggestRequests.contents(first)).containsExactlyElementsOf(contents);
		assertThat(results(first)).containsExactly("todo", "todo", "dismissed");
		assertThat(llm().calls()).isEqualTo(callsBefore);

		expectJson(patch(me, ids.get(1), Map.of("status", "done")), 200);
		JsonNode afterDone = expectJson(SuggestRequests.suggest(me, saved.sessionId()), 200);
		assertThat(afterDone.get("status").asString()).isEqualTo("finished");
		assertThat(SuggestRequests.suggestionIds(afterDone)).containsExactlyElementsOf(ids);
		assertThat(results(afterDone)).containsExactly("todo", "done", "dismissed");
		assertThat(llm().calls()).isEqualTo(callsBefore);

		DeleteRequests.delete(me, ids.get(0)).expectStatus().isEqualTo(204);
		JsonNode afterDelete = expectJson(SuggestRequests.suggest(me, saved.sessionId()), 200);
		assertThat(afterDelete.get("status").asString()).isEqualTo("finished");
		assertThat(SuggestRequests.suggestionIds(afterDelete)).containsExactly(ids.get(1), ids.get(2));
		assertThat(SuggestRequests.contents(afterDelete)).containsExactly(contents.get(1), contents.get(2));
		assertThat(results(afterDelete)).containsExactly("done", "dismissed");
		assertThat(llm().calls()).isEqualTo(callsBefore);
	}

}
