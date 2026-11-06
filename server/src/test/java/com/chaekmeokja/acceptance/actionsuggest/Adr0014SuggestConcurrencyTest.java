package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Duration;
import java.util.List;
import java.util.concurrent.CompletableFuture;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Hold;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import tools.jackson.databind.JsonNode;

/**
 * 같은 세션의 제안 받기가 겹칠 때(docs/dev/decisions/0014-action-suggestion-concurrency.md, spec "제안 상태"의 선점).
 * 한 요청만 LLM을 부르고, 그동안 온 요청은 {@code 409 SUGGESTION_IN_PROGRESS}다.
 */
class Adr0014SuggestConcurrencyTest extends ActionLlmTest {

	private static final Suggestion[] THREE = { Suggestion.of("겹쳐도 하나인 제안 1", "S1"),
			Suggestion.of("겹쳐도 하나인 제안 2", "S2"), Suggestion.of("겹쳐도 하나인 제안 3", "S3", "S4") };

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ADR 0014 V12 같은 세션에 동시에 다섯 번 × 10회 → 200과 409 SUGGESTION_IN_PROGRESS만 나옴, LLM 호출 1번, proposed 행은 한 묶음, 200들은 같은 suggestionId")
	void concurrentSuggestCallsLlmOnce() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);
		// 답하기 전에 잠깐 기다려 다른 요청이 generating을 보게 한다(제한 시간보다 짧게)
		llm().answerAfter(Duration.ofMillis(500), THREE);

		for (int round = 1; round <= 10; round++) {
			Completed s = SuggestSetup.standard(user, worker, "동시에 부른 책 " + round);
			int callsBefore = llm().calls();

			List<ApiResponse> responses = Concurrently.run(5,
					i -> ApiResponse.of(SuggestRequests.suggest(user, s.sessionId())));

			List<ActionRows.Item> proposed = rows.items(s.sessionId(), "proposed");
			assertThat(proposed).as("round %d", round).extracting(ActionRows.Item::slot).containsExactly(1, 2, 3);
			assertThat(rows.items(s.sessionId())).as("round %d", round).hasSize(3);
			List<String> ids = proposed.stream().map(ActionRows.Item::publicId).toList();
			assertThat(llm().calls() - callsBefore).as("round %d", round).isEqualTo(1);
			assertThat(responses).as("round %d", round).extracting(ApiResponse::status).containsAnyOf(200)
				.allSatisfy(st -> assertThat(st).isIn(200, 409));
			for (ApiResponse r : responses) {
				if (r.status() == 200) {
					assertThat(SuggestRequests.suggestionIds(r.body())).as("round %d", round)
						.containsExactlyElementsOf(ids);
				}
				else {
					assertThat(r.body().get("code").asString()).as("round %d", round)
						.isEqualTo("SUGGESTION_IN_PROGRESS");
				}
			}
			assertThat(rows.state(s.sessionId()).llmCallsUsed()).as("round %d", round).isEqualTo(1);
		}
	}

	@Test
	@DisplayName("ADR 0014 V13 LLM이 기다리는 동안 다른 요청 → 409 SUGGESTION_IN_PROGRESS / LLM이 답한 뒤 → 200, 같은 제안")
	void requestWhileGeneratingIsInProgress() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "기다리는 동안 부른 책");
		Hold hold = llm().holdNext(THREE);

		CompletableFuture<ApiResponse> first = CompletableFuture
			.supplyAsync(() -> ApiResponse.of(SuggestRequests.suggest(user, s.sessionId())));
		hold.awaitEntered();

		expectError(SuggestRequests.suggest(user, s.sessionId()), 409, "SUGGESTION_IN_PROGRESS");
		assertThat(rows.state(s.sessionId()).status()).isEqualTo("generating");
		assertThat(rows.items(s.sessionId())).isEmpty();

		hold.release();
		ApiResponse firstResponse = first.join();
		assertThat(firstResponse.status()).isEqualTo(200);
		List<String> ids = SuggestRequests.suggestionIds(firstResponse.body());
		assertThat(ids).hasSize(3);

		JsonNode after = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		assertThat(SuggestRequests.suggestionIds(after)).containsExactlyElementsOf(ids);
		assertThat(SuggestRequests.contents(after)).containsExactly("겹쳐도 하나인 제안 1", "겹쳐도 하나인 제안 2", "겹쳐도 하나인 제안 3");
		assertThat(llm().calls()).isEqualTo(1);
	}

	@Test
	@DisplayName("ADR 0014 V17 DB 안전망: slot 1의 proposed가 있는데 같은 slot에 proposed를 넣으면 → 유일 제약 위반 / 같은 slot이 dismissed면 → 들어감")
	void proposedSlotIsUniqueInDatabase() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "안전망을 볼 책");
		llm().answer(THREE);
		expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		ActionRows.Item slotOne = rows.items(s.sessionId(), "proposed").get(0);
		assertThat(slotOne.slot()).isEqualTo(1);

		assertThatThrownBy(() -> rows.insertItem(s.sessionId(), 1, "proposed"))
			.isInstanceOf(DataIntegrityViolationException.class);
		assertThat(rows.items(s.sessionId(), "proposed")).hasSize(3);

		// 대조: slot 1의 제안이 dismissed면 같은 slot에 proposed가 들어간다
		rows.setItemStatus(slotOne.publicId(), "dismissed");
		assertThatCode(() -> rows.insertItem(s.sessionId(), 1, "proposed")).doesNotThrowAnyException();
		assertThat(rows.items(s.sessionId(), "proposed")).extracting(ActionRows.Item::slot).containsExactly(1, 2, 3);
		assertThat(rows.items(s.sessionId())).hasSize(4);
	}

}
