package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.LinkedHashMap;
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
 * 서버가 LLM 응답을 검증한다(docs/work/2026-11-05-action-suggest/spec.md "LLM 입력과 검증", P-ACT-01). 표준 세션은 문장이
 * 4개라 번호는 S1~S4다.
 */
class Act01ValidationTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-01 P-ACT-01 V7 LLM이 준 번호 밖 근거(S9), 근거 0개·4개, 201자 문구, 공백 문구를 섞어서 → 그 제안만 버리고 나머지는 200 / 모두 어긋나면 → 503 ACTION_UNAVAILABLE, 상태 none, 제안 행 0")
	void invalidSuggestionsAreDropped() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);
		Map<String, Suggestion> invalid = new LinkedHashMap<>();
		invalid.put("번호 밖 근거", Suggestion.of("없는 문장에 기댄 제안", "S9"));
		invalid.put("근거 0개", Suggestion.of("근거 없는 제안"));
		invalid.put("근거 4개", Suggestion.of("근거가 넷인 제안", "S1", "S2", "S3", "S4"));
		invalid.put("201자 문구", Suggestion.of("가".repeat(201), "S1"));
		invalid.put("공백 문구", Suggestion.of("   ", "S2"));

		// 어긋난 제안 하나 + 맞는 제안 둘 → 맞는 둘만
		int n = 0;
		for (Map.Entry<String, Suggestion> bad : invalid.entrySet()) {
			Completed s = SuggestSetup.standard(user, worker, "검증할 책 " + (++n));
			llm().answer(bad.getValue(), Suggestion.of("맞는 제안 하나", "S1"), Suggestion.of("맞는 제안 둘", "S2", "S3"));

			JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

			assertThat(SuggestRequests.contents(body)).as(bad.getKey()).containsExactly("맞는 제안 하나", "맞는 제안 둘");
			assertThat(SuggestRequests.sourceIds(body.get("suggestions").get(1))).as(bad.getKey())
				.containsExactly(s.highlightIds().get(1), s.highlightIds().get(2));
			assertThat(rows.items(s.sessionId(), "proposed")).as(bad.getKey()).hasSize(2);
		}

		// 대조: 200자 문구는 맞는 제안이다
		Completed edge = SuggestSetup.standard(user, worker, "200자를 받는 책");
		llm().answer(Suggestion.of("나".repeat(200), "S1"));
		JsonNode edgeBody = expectJson(SuggestRequests.suggest(user, edge.sessionId()), 200);
		assertThat(SuggestRequests.contents(edgeBody)).containsExactly("나".repeat(200));

		// 모두 어긋남 → 503, 상태 none, 행 0
		Completed allBad = SuggestSetup.standard(user, worker, "모두 어긋난 책");
		List<Suggestion> all = List.copyOf(invalid.values());
		llm().answer(all.toArray(Suggestion[]::new));

		expectError(SuggestRequests.suggest(user, allBad.sessionId()), 503, "ACTION_UNAVAILABLE");
		assertThat(rows.statusOrNone(allBad.sessionId())).isEqualTo("none");
		assertThat(rows.items(allBad.sessionId())).isEmpty();
	}

}
