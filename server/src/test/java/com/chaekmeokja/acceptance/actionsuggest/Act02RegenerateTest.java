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
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * 고르지 않은 것만 다시 제안받는다(docs/work/2026-11-05-action-suggest/spec.md
 * "POST /sessions/{sessionId}/action-suggestions/regenerate", ACT-02, P-ACT-02). 응답은 HTTP로, {@code slot}·행 상태·
 * {@code regenerations_used}는 {@link ActionRows}로 본다.
 */
// 이 테스트는 상한에 닿았을 때의 동작을 본다. 정책 값은 고정해 둔다(운영 값은 docs/work/2026-11-13-action-cost-guard).
// 네 클래스가 같은 값이라 컨텍스트 하나를 함께 쓴다. 테스트 DB 연결(상한 100)을 쥐고 있지 않게 쉬는 연결을 남기지 않는다(testing.md Known pitfalls)
@TestPropertySource(properties = { "chaekmeokja.policies.max-regenerations=3",
		"chaekmeokja.policies.action-llm-calls-max=6", "spring.datasource.hikari.maximum-pool-size=2",
		"spring.datasource.hikari.minimum-idle=0", "spring.datasource.hikari.idle-timeout=10000" })
class Act02RegenerateTest extends ActionLlmTest {

	private static final Suggestion[] FIRST = { Suggestion.of("처음 제안 하나", "S1"), Suggestion.of("처음 제안 둘", "S2"),
			Suggestion.of("처음 제안 셋", "S3", "S4") };

	@Autowired
	private DataSource dataSource;

	/** 표준 세션에서 {@link #FIRST} 세 개를 받아 둔 세션과 그 제안 ID(slot 순) */
	private record Suggested(Completed session, List<String> ids) {
	}

	private Suggested suggested(TestUser user, String bookTitle) {
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), bookTitle);
		llm().answer(FIRST);
		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		List<String> ids = SuggestRequests.suggestionIds(body);
		if (ids.size() != 3) {
			throw new IllegalStateException("준비: 첫 제안이 세 개가 아니다 " + ids.size());
		}
		return new Suggested(s, ids);
	}

	@Test
	@DisplayName("ACT-02 V18 제안 3개 중 1개를 남기고 → 200, 남긴 것은 같은 ID·slot, 나머지 두 행 replaced, 새 proposed 2개는 빈 slot, regenerationsLeft 2, LLM 입력에 남긴 문구")
	void keepsOneAndReplacesTheRest() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = suggested(user, "하나만 남기는 책");
		String sessionId = sg.session().sessionId();
		String kept = sg.ids().get(1);
		llm().answer(Suggestion.of("새 제안 가", "S1"), Suggestion.of("새 제안 나", "S4"));

		JsonNode body = expectJson(RegenerateRequests.regenerate(user, sessionId, List.of(kept)), 200);

		assertThat(body.get("status").asString()).isEqualTo("proposed");
		assertThat(body.get("regenerationsLeft").asInt()).isEqualTo(2);
		List<String> ids = SuggestRequests.suggestionIds(body);
		List<String> contents = SuggestRequests.contents(body);
		assertThat(ids).hasSize(3);
		assertThat(ids.get(1)).isEqualTo(kept);
		assertThat(contents.get(1)).isEqualTo("처음 제안 둘");
		assertThat(List.of(contents.get(0), contents.get(2))).containsExactlyInAnyOrder("새 제안 가", "새 제안 나");
		assertThat(ids).doesNotContain(sg.ids().get(0), sg.ids().get(2));

		List<ActionRows.Item> proposed = rows.items(sessionId, "proposed");
		assertThat(proposed).extracting(ActionRows.Item::slot).containsExactly(1, 2, 3);
		assertThat(proposed).extracting(ActionRows.Item::publicId).containsExactlyElementsOf(ids);
		assertThat(proposed.get(1).publicId()).isEqualTo(kept);
		assertThat(rows.items(sessionId, "replaced")).extracting(ActionRows.Item::publicId)
			.containsExactlyInAnyOrder(sg.ids().get(0), sg.ids().get(2));
		assertThat(rows.items(sessionId)).hasSize(5);
		assertThat(rows.state(sessionId).status()).isEqualTo("generated");
		assertThat(rows.state(sessionId).regenerationsUsed()).isEqualTo(1);

		assertThat(llm().calls()).isEqualTo(2);
		assertThat(llm().lastRequest().keptContents()).containsExactly("처음 제안 둘");
		assertThat(llm().lastRequest().count()).isEqualTo(2);
	}

	@Test
	@DisplayName("ACT-02 P-ACT-03 V19 LLM이 1개만 → proposed 2개(남긴 것 + 새 것)")
	void fewerNewSuggestionsAreNotFilled() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = suggested(user, "하나만 새로 받는 책");
		String sessionId = sg.session().sessionId();
		String kept = sg.ids().get(0);
		llm().answer(Suggestion.of("새로 받은 하나", "S2"));

		JsonNode body = expectJson(RegenerateRequests.regenerate(user, sessionId, List.of(kept)), 200);

		assertThat(SuggestRequests.suggestionIds(body)).hasSize(2).contains(kept);
		assertThat(SuggestRequests.contents(body)).containsExactlyInAnyOrder("처음 제안 하나", "새로 받은 하나");
		List<ActionRows.Item> proposed = rows.items(sessionId, "proposed");
		assertThat(proposed).hasSize(2);
		assertThat(proposed).extracting(ActionRows.Item::publicId).contains(kept);
		assertThat(rows.items(sessionId, "replaced")).hasSize(2);
	}

	@Test
	@DisplayName("ACT-02 P-ACT-02 V20 세 번 다시 제안한 뒤 네 번째 → 409 REGENERATE_LIMIT, LLM 안 부름 / 세 번째 → 200 regenerationsLeft 0")
	void regenerationIsLimitedToThree() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = suggested(user, "세 번까지 다시 받는 책");
		String sessionId = sg.session().sessionId();
		llm().answer(Suggestion.of("다시 받은 제안 하나", "S1"), Suggestion.of("다시 받은 제안 둘", "S2"),
				Suggestion.of("다시 받은 제안 셋", "S3"));

		JsonNode first = expectJson(RegenerateRequests.regenerate(user, sessionId, List.of()), 200);
		assertThat(first.get("regenerationsLeft").asInt()).isEqualTo(2);
		JsonNode second = expectJson(RegenerateRequests.regenerate(user, sessionId, List.of()), 200);
		assertThat(second.get("regenerationsLeft").asInt()).isEqualTo(1);
		JsonNode third = expectJson(RegenerateRequests.regenerate(user, sessionId, List.of()), 200);
		assertThat(third.get("regenerationsLeft").asInt()).isEqualTo(0);
		assertThat(llm().calls()).isEqualTo(4);
		List<ActionRows.Item> itemsAfterThird = rows.items(sessionId);

		expectError(RegenerateRequests.regenerate(user, sessionId, List.of()), 409, "REGENERATE_LIMIT");

		assertThat(llm().calls()).isEqualTo(4);
		assertThat(rows.items(sessionId)).isEqualTo(itemsAfterThird);
		assertThat(rows.state(sessionId).regenerationsUsed()).isEqualTo(3);
		assertThat(rows.state(sessionId).status()).isEqualTo("generated");
	}

	@Test
	@DisplayName("ACT-02 V21 다시 제안 중 LLM 실패 → 503, regenerationsLeft 그대로, 제안 행 그대로, 상태 generated")
	void failedRegenerationKeepsEverything() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = suggested(user, "다시 받다 실패하는 책");
		String sessionId = sg.session().sessionId();
		List<ActionRows.Item> itemsBefore = rows.items(sessionId);
		llm().failNext();

		expectError(RegenerateRequests.regenerate(user, sessionId, List.of(sg.ids().get(0))), 503,
				"ACTION_UNAVAILABLE");

		assertThat(llm().calls()).isEqualTo(2);
		assertThat(rows.items(sessionId)).isEqualTo(itemsBefore);
		assertThat(rows.state(sessionId).status()).isEqualTo("generated");
		assertThat(rows.state(sessionId).regenerationsUsed()).isEqualTo(0);
		JsonNode again = expectJson(SuggestRequests.suggest(user, sessionId), 200);
		assertThat(again.get("regenerationsLeft").asInt()).isEqualTo(3);
		assertThat(SuggestRequests.suggestionIds(again)).containsExactlyElementsOf(sg.ids());
		assertThat(llm().calls()).isEqualTo(2);
	}

	@Test
	@DisplayName("ACT-02 V22 keepIds에 다른 세션의 제안, replaced된 제안, 같은 ID 두 번, 제안 3개 모두 → 각 422 VALIDATION_FAILED, LLM 안 부름 / [] → 200, 모두 교체")
	void invalidKeepIdsAreRejected() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested other = suggested(user, "다른 세션의 책");
		Suggested sg = suggested(user, "남길 것을 잘못 고르는 책");
		String sessionId = sg.session().sessionId();
		// 제안 하나를 replaced로 만든다: 앞 둘을 남기고 다시 제안
		llm().answer(Suggestion.of("셋째 자리 새 제안", "S2"));
		JsonNode afterOne = expectJson(
				RegenerateRequests.regenerate(user, sessionId, List.of(sg.ids().get(0), sg.ids().get(1))), 200);
		String replaced = sg.ids().get(2);
		List<String> proposedIds = SuggestRequests.suggestionIds(afterOne);
		assertThat(proposedIds).hasSize(3).doesNotContain(replaced);
		int callsBefore = llm().calls();
		List<ActionRows.Item> itemsBefore = rows.items(sessionId);

		expectError(RegenerateRequests.regenerate(user, sessionId, List.of(other.ids().get(0))), 422,
				"VALIDATION_FAILED");
		expectError(RegenerateRequests.regenerate(user, sessionId, List.of(replaced)), 422, "VALIDATION_FAILED");
		expectError(RegenerateRequests.regenerate(user, sessionId, List.of(proposedIds.get(0), proposedIds.get(0))),
				422, "VALIDATION_FAILED");
		expectError(RegenerateRequests.regenerate(user, sessionId, proposedIds), 422, "VALIDATION_FAILED");

		assertThat(llm().calls()).isEqualTo(callsBefore);
		assertThat(rows.items(sessionId)).isEqualTo(itemsBefore);
		assertThat(rows.state(sessionId).regenerationsUsed()).isEqualTo(1);
		assertThat(rows.items(other.session().sessionId(), "proposed")).extracting(ActionRows.Item::publicId)
			.containsExactlyElementsOf(other.ids());

		// 대조: [] → 모두 교체
		llm().answer(Suggestion.of("모두 바꾼 제안 하나", "S1"), Suggestion.of("모두 바꾼 제안 둘", "S2"),
				Suggestion.of("모두 바꾼 제안 셋", "S3"));
		JsonNode all = expectJson(RegenerateRequests.regenerate(user, sessionId, List.of()), 200);
		assertThat(SuggestRequests.contents(all)).containsExactlyInAnyOrder("모두 바꾼 제안 하나", "모두 바꾼 제안 둘",
				"모두 바꾼 제안 셋");
		assertThat(SuggestRequests.suggestionIds(all)).doesNotContainAnyElementsOf(proposedIds);
		assertThat(rows.items(sessionId, "replaced")).extracting(ActionRows.Item::publicId)
			.containsAll(proposedIds).contains(replaced).hasSize(4);
		assertThat(rows.items(sessionId, "proposed")).extracting(ActionRows.Item::slot).containsExactly(1, 2, 3);
		assertThat(llm().calls()).isEqualTo(callsBefore + 1);
		assertThat(llm().lastRequest().keptContents()).isEmpty();
		assertThat(llm().lastRequest().count()).isEqualTo(3);
	}

	@Test
	@DisplayName("ACT-02 V23 none(첫 제안 실패한) 세션·finished 세션 → 409 INVALID_STATE")
	void noneAndFinishedCannotRegenerate() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);

		Completed failed = SuggestSetup.standard(user, new WorkerResults(dataSource), "첫 제안이 실패한 책");
		llm().failNext();
		expectError(SuggestRequests.suggest(user, failed.sessionId()), 503, "ACTION_UNAVAILABLE");
		assertThat(rows.statusOrNone(failed.sessionId())).isEqualTo("none");
		int callsBefore = llm().calls();

		expectError(RegenerateRequests.regenerate(user, failed.sessionId(), List.of()), 409, "INVALID_STATE");
		assertThat(llm().calls()).isEqualTo(callsBefore);
		assertThat(rows.statusOrNone(failed.sessionId())).isEqualTo("none");
		assertThat(rows.items(failed.sessionId())).isEmpty();

		Suggested finished = suggested(user, "고르기를 마친 책");
		String finishedId = finished.session().sessionId();
		rows.setSuggestionStatus(finishedId, "finished");
		List<ActionRows.Item> itemsBefore = rows.items(finishedId);
		int callsBeforeFinished = llm().calls();

		expectError(RegenerateRequests.regenerate(user, finishedId, List.of()), 409, "INVALID_STATE");
		assertThat(llm().calls()).isEqualTo(callsBeforeFinished);
		assertThat(rows.items(finishedId)).isEqualTo(itemsBefore);
		assertThat(rows.state(finishedId).status()).isEqualTo("finished");
	}

}
