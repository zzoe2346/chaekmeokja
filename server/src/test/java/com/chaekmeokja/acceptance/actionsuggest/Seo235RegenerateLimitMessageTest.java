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
 * SEO-235 {@code REGENERATE_LIMIT} 응답 문구를 앱 말에 맞춘다. 기본 설정(세션당 다시 제안 1회) 그대로 쓴다.
 */
class Seo235RegenerateLimitMessageTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("SEO-235 다시 제안을 다 쓴 세션에서 또 다시 제안 → 409 REGENERATE_LIMIT, message \"다시 제안을 다 썼어요\"")
	void regenerateLimitMessageUsesAppWording() {
		TestUser user = signUp();
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "다시 제안을 다 쓴 책");
		llm().answer(Suggestion.of("처음 제안 하나", "S1"), Suggestion.of("처음 제안 둘", "S2"),
				Suggestion.of("처음 제안 셋", "S3"));
		expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		llm().answer(Suggestion.of("다시 받은 제안 하나", "S1"), Suggestion.of("다시 받은 제안 둘", "S2"),
				Suggestion.of("다시 받은 제안 셋", "S4"));
		JsonNode first = expectJson(RegenerateRequests.regenerate(user, s.sessionId(), List.of()), 200);
		assertThat(first.get("regenerationsLeft").asInt()).isEqualTo(0);

		JsonNode limit = expectError(RegenerateRequests.regenerate(user, s.sessionId(), List.of()), 409,
				"REGENERATE_LIMIT");
		assertThat(limit.get("message").asString()).isEqualTo("다시 제안을 다 썼어요");
	}

}
