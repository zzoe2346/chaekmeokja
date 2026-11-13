package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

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
 * 해보기 스위치를 정하지 않은 서버(docs/work/2026-11-13-action-cost-guard/spec.md "스위치", ACT-08). 설정을 고정하지 않아
 * {@code chaekmeokja.llm.action-suggest-enabled}가 기본값이다. {@link Act08SwitchOffTest}의 대조와 V10을 본다.
 */
class Act08SwitchOnTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-08 V1 대조: 스위치 켜짐, 문장 2개를 남기고 되짚어 보기 완료 → next: action, 나머지 응답·세션 상태·저장된 문장은 꺼짐일 때와 같음")
	void completeGoesToAction() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		List<String> texts = SuggestSetup.texts("스위치를 켠 날의 책", 2);
		String sessionId = SuggestSetup.reviewing(user, new WorkerResults(dataSource), "스위치를 켠 날의 책", texts)
			.sessionId();

		JsonNode body = SuggestSetup.complete(user, sessionId);

		assertThat(body.get("next").asString()).isEqualTo("action");
		assertThat(SwitchSetup.fieldNames(body)).containsExactlyInAnyOrder("savedCount", "sentenceCount",
				"highlightIds", "next");
		assertThat(body.get("savedCount").asInt()).isEqualTo(2);
		assertThat(body.get("sentenceCount").asInt()).isEqualTo(2);
		assertThat(body.get("highlightIds")).hasSize(2);
		assertThat(SwitchSetup.sessionStatus(user, sessionId)).isEqualTo("done");
		List<Map<String, Object>> highlights = rows.highlights(sessionId);
		assertThat(highlights).extracting(h -> h.get("review_status")).containsExactly("confirmed", "confirmed");
		assertThat(highlights).extracting(h -> h.get("text")).containsExactlyElementsOf(texts);
	}

	@Test
	@DisplayName("ACT-08 V5 대조: 스위치 켜짐, 제안이 없는 완료 세션에 제안 요청 → 200")
	void suggestWorks() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "제안을 켠 책");
		llm().answer(Suggestion.of("켠 날의 제안 하나", "S1"), Suggestion.of("켠 날의 제안 둘", "S2"),
				Suggestion.of("켠 날의 제안 셋", "S3"));

		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

		assertThat(SuggestRequests.contents(body)).containsExactly("켠 날의 제안 하나", "켠 날의 제안 둘", "켠 날의 제안 셋");
		assertThat(llm().calls()).isEqualTo(1);
		assertThat(rows.state(s.sessionId()).status()).isEqualTo("generated");
		assertThat(rows.state(s.sessionId()).llmCallsUsed()).isEqualTo(1);
	}

	@Test
	@DisplayName("ACT-08 V10 ACTION_SUGGEST_ENABLED가 없음 → 켜짐으로 동작: 완료 next: action, 제안 200, 다시 제안 200")
	void missingSwitchMeansOn() {
		TestUser user = signUp();
		String sessionId = SuggestSetup.reviewing(user, new WorkerResults(dataSource), "스위치를 정하지 않은 책",
				SuggestSetup.texts("스위치를 정하지 않은 책", 4)).sessionId();

		JsonNode done = SuggestSetup.complete(user, sessionId);
		assertThat(done.get("next").asString()).isEqualTo("action");

		llm().answer(Suggestion.of("기본값 제안 하나", "S1"), Suggestion.of("기본값 제안 둘", "S2"),
				Suggestion.of("기본값 제안 셋", "S3"));
		expectJson(SuggestRequests.suggest(user, sessionId), 200);
		llm().answer(Suggestion.of("기본값 다시 제안 하나", "S1"), Suggestion.of("기본값 다시 제안 둘", "S2"),
				Suggestion.of("기본값 다시 제안 셋", "S4"));
		JsonNode again = expectJson(RegenerateRequests.regenerate(user, sessionId, List.of()), 200);

		assertThat(SuggestRequests.contents(again)).containsExactly("기본값 다시 제안 하나", "기본값 다시 제안 둘", "기본값 다시 제안 셋");
		assertThat(llm().calls()).isEqualTo(2);
	}

}
