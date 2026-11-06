package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 같은 세션의 다시 제안이 겹칠 때(docs/work/2026-11-05-action-suggest/spec.md "제안 상태"의 선점, ADR 0014).
 * 한 요청만 {@code generated}를 {@code generating}으로 바꾸고, 다른 요청은 {@code 409 SUGGESTION_IN_PROGRESS}다.
 */
class Act02RegenerateConcurrencyTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-02 V24 다시 제안을 동시에 두 번 × 10회 → 하나는 200, 하나는 409 SUGGESTION_IN_PROGRESS, regenerations_used 1 늘어남, proposed 최대 3")
	void concurrentRegenerateRunsOnce() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);

		for (int round = 1; round <= 10; round++) {
			Completed s = SuggestSetup.standard(user, worker, "동시에 다시 받는 책 " + round);
			llm().answer(Suggestion.of("겹치기 전 제안 하나", "S1"), Suggestion.of("겹치기 전 제안 둘", "S2"),
					Suggestion.of("겹치기 전 제안 셋", "S3"));
			List<String> ids = SuggestRequests
				.suggestionIds(expectJson(SuggestRequests.suggest(user, s.sessionId()), 200));
			// 답하기 전에 잠깐 기다려 다른 요청이 generating을 보게 한다(제한 시간보다 짧게)
			llm().answerAfter(Duration.ofMillis(500), Suggestion.of("겹친 뒤 제안 하나", "S2"),
					Suggestion.of("겹친 뒤 제안 둘", "S4"));
			int callsBefore = llm().calls();

			List<ApiResponse> responses = Concurrently.run(2,
					i -> ApiResponse.of(RegenerateRequests.regenerate(user, s.sessionId(), List.of(ids.get(0)))));

			assertThat(responses).as("round %d", round).extracting(ApiResponse::status)
				.containsExactlyInAnyOrder(200, 409);
			for (ApiResponse r : responses) {
				if (r.status() == 409) {
					assertThat(r.body().get("code").asString()).as("round %d", round)
						.isEqualTo("SUGGESTION_IN_PROGRESS");
				}
			}
			assertThat(rows.state(s.sessionId()).regenerationsUsed()).as("round %d", round).isEqualTo(1);
			assertThat(rows.state(s.sessionId()).status()).as("round %d", round).isEqualTo("generated");
			assertThat(rows.items(s.sessionId(), "proposed")).as("round %d", round).hasSizeLessThanOrEqualTo(3)
				.extracting(ActionRows.Item::publicId).contains(ids.get(0));
			assertThat(llm().calls() - callsBefore).as("round %d", round).isEqualTo(1);
		}
	}

}
