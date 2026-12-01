package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * SEO-235 {@code SUGGESTION_IN_PROGRESS} 응답 문구를 앱 말에 맞춘다. 이 코드를 내는 세 요청(제안 받기, 다시 제안, 골라 저장하기)을 모두 본다.
 * 방금 시작한 generating 상태는 API로 만들 수 없어(LLM이 답하는 동안만 있다) {@link ActionRows#insertStuckGenerating}으로 넣는다.
 */
class Seo235SuggestionInProgressMessageTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("SEO-235 generating 세션에 제안 받기·다시 제안·골라 저장하기 → 409 SUGGESTION_IN_PROGRESS, message \"해볼 것을 고르고 있어요\"")
	void inProgressMessageUsesAppWording() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed generating = SuggestSetup.standard(user, new WorkerResults(dataSource), "제안을 고르는 중인 책");
		rows.insertStuckGenerating(generating.sessionId(), 1, clock().now(), 1);

		JsonNode suggest = expectError(SuggestRequests.suggest(user, generating.sessionId()), 409,
				"SUGGESTION_IN_PROGRESS");
		assertThat(suggest.get("message").asString()).isEqualTo("해볼 것을 고르고 있어요");

		JsonNode regenerate = expectError(RegenerateRequests.regenerate(user, generating.sessionId(), List.of()), 409,
				"SUGGESTION_IN_PROGRESS");
		assertThat(regenerate.get("message").asString()).isEqualTo("해볼 것을 고르고 있어요");

		JsonNode finish = expectError(
				FinishRequests.finish(user, generating.sessionId(), UUID.randomUUID().toString(), List.of()), 409,
				"SUGGESTION_IN_PROGRESS");
		assertThat(finish.get("message").asString()).isEqualTo("해볼 것을 고르고 있어요");
	}

}
