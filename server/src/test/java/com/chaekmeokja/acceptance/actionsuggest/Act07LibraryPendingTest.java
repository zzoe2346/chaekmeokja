package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 서재 {@code pending}의 action 줄(docs/work/2026-11-05-action-suggest/spec.md "다른 모듈에 채우는 것", ACT-07). 고르기 전에 나간
 * ({@code generated}) 세션만 나오고, review 줄과 합쳐 {@code endedAt} 최근 순이다. 사용자당 열린 세션은 하나라 세션은 차례로
 * 시작하고 끝낸다. 시계는 테스트마다 {@code 2026-11-02T00:00:00Z}에서 시작하고, 세션은 시계를 움직인 뒤 그 시각에 끝난다.
 */
class Act07LibraryPendingTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-07 V50 generated 세션 1개, finished 1개, 첫 제안 실패한 none 1개, reviewing 1개 → pending이 review 1줄 + action 1줄(suggestionCount: 3), endedAt 최근 순, pendingTotal: 2 / generated 세션에서 다시 제안한 뒤 → generated_at 그대로, pending 순서 안 바뀜")
	void pendingHasGeneratedSessionOnly() {
		TestUser me = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);
		PendingRows pending = new PendingRows(dataSource);

		// 00:05에 끝난 세션: 제안을 받고 넘겨 finished
		clock().advance(Duration.ofMinutes(5));
		FinishRequests.Suggested finished = FinishRequests.suggested(me, dataSource, llm(), "다 고른 책");
		expectJson(FinishRequests.finish(me, finished.sessionId(), UUID.randomUUID().toString(), List.of()), 201);
		assertThat(rows.statusOrNone(finished.sessionId())).isEqualTo("finished");

		// 00:10에 끝난 세션: 첫 제안이 실패해 none
		clock().advance(Duration.ofMinutes(5));
		SuggestSetup.Completed failed = SuggestSetup.standard(me, worker, "제안이 실패한 책");
		llm().failNext();
		SuggestRequests.suggest(me, failed.sessionId()).expectStatus().isEqualTo(503);
		assertThat(rows.statusOrNone(failed.sessionId())).isEqualTo("none");

		// 00:15에 끝난 세션: 나중에(00:25) 제안을 받고 고르지 않고 나감 → generated
		clock().advance(Duration.ofMinutes(5));
		SuggestSetup.Completed generated = SuggestSetup.standard(me, worker, "고르다 만 책");

		// 00:20에 끝난 reviewing 세션
		clock().advance(Duration.ofMinutes(5));
		SuggestSetup.Reviewing reviewing = SuggestSetup.reviewing(me, worker, "되짚다 만 책",
				SuggestSetup.texts("되짚다 만 책", 2));

		// 00:25에 제안 받기. 처음 만든 시각(generated_at)이 끝낸 시각보다 늦어, generated_at 순이면 순서가 뒤집힌다
		clock().advance(Duration.ofMinutes(5));
		llm().answer(Suggestion.of("고르다 만 제안 하나", "S1", "S2"), Suggestion.of("고르다 만 제안 둘", "S3"),
				Suggestion.of("고르다 만 제안 셋", "S4"));
		JsonNode suggested = expectJson(SuggestRequests.suggest(me, generated.sessionId()), 200);
		List<String> suggestionIds = SuggestRequests.suggestionIds(suggested);
		assertThat(rows.statusOrNone(generated.sessionId())).isEqualTo("generated");

		JsonNode library = LibraryRequests.library(me);
		assertThat(LibraryRequests.pendingSessionIds(library)).containsExactly(reviewing.sessionId(),
				generated.sessionId());
		assertThat(LibraryRequests.pendingTypes(library)).containsExactly("review", "action");
		assertThat(library.get("pendingTotal").asInt()).isEqualTo(2);
		assertThat(library.get("pending").get(0).get("endedAt").asString()).isEqualTo("2026-11-02T00:20:00Z");

		JsonNode action = library.get("pending").get(1);
		assertThat(action.properties().stream().map(e -> e.getKey()).toList()).containsExactlyInAnyOrder("type",
				"sessionId", "bookTitle", "suggestionCount", "endedAt");
		assertThat(action.get("type").asString()).isEqualTo("action");
		assertThat(action.get("sessionId").asString()).isEqualTo(generated.sessionId());
		assertThat(action.get("bookTitle").asString()).isEqualTo("고르다 만 책");
		assertThat(action.get("suggestionCount").asInt()).isEqualTo(3);
		assertThat(action.get("endedAt").asString()).isEqualTo("2026-11-02T00:15:00Z");

		Instant generatedAt = pending.generatedAt(generated.sessionId());
		assertThat(generatedAt).isEqualTo(Instant.parse("2026-11-02T00:25:00Z"));

		// 00:30에 하나를 남기고 다시 제안
		clock().advance(Duration.ofMinutes(5));
		llm().answer(Suggestion.of("다시 받은 제안 하나", "S3"), Suggestion.of("다시 받은 제안 둘", "S4"));
		expectJson(RegenerateRequests.regenerate(me, generated.sessionId(), List.of(suggestionIds.get(0))), 200);

		assertThat(pending.generatedAt(generated.sessionId())).isEqualTo(generatedAt);
		JsonNode after = LibraryRequests.library(me);
		assertThat(LibraryRequests.pendingSessionIds(after)).containsExactly(reviewing.sessionId(),
				generated.sessionId());
		assertThat(LibraryRequests.pendingTypes(after)).containsExactly("review", "action");
		assertThat(after.get("pendingTotal").asInt()).isEqualTo(2);
		assertThat(after.get("pending").get(1).get("endedAt").asString()).isEqualTo("2026-11-02T00:15:00Z");
	}

	@Test
	@DisplayName("ACT-07 V51 action pending 21개 → 20줄, pendingTotal: 21 / 다른 사용자의 세션 → 없음")
	void pendingCappedAndOwnOnly() {
		WorkerResults worker = new WorkerResults(dataSource);
		llm().answer(Suggestion.of("서재에 남을 제안 하나", "S1", "S2"), Suggestion.of("서재에 남을 제안 둘", "S3"),
				Suggestion.of("서재에 남을 제안 셋", "S4"));

		// 다른 사용자의 generated 세션
		TestUser other = signUp();
		SuggestSetup.Completed others = SuggestSetup.standard(other, worker, "남이 고르다 만 책");
		expectJson(SuggestRequests.suggest(other, others.sessionId()), 200);

		// 내 generated 세션 21개, 1분 간격으로 끝냄
		TestUser me = signUp();
		List<String> mine = new ArrayList<>();
		for (int i = 0; i < 21; i++) {
			clock().advance(Duration.ofMinutes(1));
			SuggestSetup.Completed s = SuggestSetup.standard(me, worker, "고르다 만 책 " + i);
			expectJson(SuggestRequests.suggest(me, s.sessionId()), 200);
			mine.add(s.sessionId());
		}

		JsonNode library = LibraryRequests.library(me);
		assertThat(library.get("pending")).hasSize(20);
		assertThat(library.get("pendingTotal").asInt()).isEqualTo(21);
		// 가장 먼저 끝낸 세션(0번)이 빠지고 최근 순, 남의 세션은 없다
		assertThat(LibraryRequests.pendingSessionIds(library)).containsExactlyElementsOf(mine.subList(1, 21).reversed());
		assertThat(LibraryRequests.pendingTypes(library)).containsOnly("action");

		// 대조: 남의 서재에는 남의 세션만 나온다
		JsonNode othersLibrary = LibraryRequests.library(other);
		assertThat(LibraryRequests.pendingSessionIds(othersLibrary)).containsExactly(others.sessionId());
		assertThat(othersLibrary.get("pendingTotal").asInt()).isEqualTo(1);
	}

}
