package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.FinishRequests.pick;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.FinishRequests.Suggested;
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
 * 제안을 골라 저장하거나 넘긴다(docs/work/2026-11-05-action-suggest/spec.md
 * "POST /sessions/{sessionId}/action-suggestions/finish", ACT-02·03). 응답은 HTTP로, 행 상태·{@code saved_at}·
 * {@code original_content}·제안 상태는 {@link ActionRows}로 본다.
 */
class Act02FinishTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	private Suggested suggested(TestUser user, String bookTitle) {
		return FinishRequests.suggested(user, dataSource, llm(), bookTitle);
	}

	private static String newKey() {
		return UUID.randomUUID().toString();
	}

	@Test
	@DisplayName("ACT-02 V25 3개 중 2개(slot 3·1) 고름 → 201, actions 2개 slot 1·3 순, todo, saved_at 있음, 나머지 1개 dismissed, 상태 finished")
	void savesPickedInSlotOrder() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = suggested(user, "두 개를 고르는 책");
		String sessionId = sg.sessionId();

		JsonNode body = expectJson(FinishRequests.finish(user, sessionId, newKey(),
				List.of(pick(sg.ids().get(2)), pick(sg.ids().get(0)))), 201);

		assertThat(FinishRequests.actionIds(body)).containsExactly(sg.ids().get(0), sg.ids().get(2));
		assertThat(FinishRequests.actionContents(body)).containsExactly("저장할 제안 하나", "저장할 제안 셋");
		assertThat(FinishRequests.actionStatuses(body)).containsExactly("todo", "todo");

		List<ActionRows.Item> todo = rows.items(sessionId, "todo");
		assertThat(todo).extracting(ActionRows.Item::slot).containsExactly(1, 3);
		assertThat(todo).extracting(ActionRows.Item::publicId).containsExactly(sg.ids().get(0), sg.ids().get(2));
		assertThat(rows.savedAt(sg.ids().get(0))).isEqualTo(clock().now());
		assertThat(rows.savedAt(sg.ids().get(2))).isEqualTo(clock().now());
		assertThat(rows.items(sessionId, "dismissed")).extracting(ActionRows.Item::publicId)
			.containsExactly(sg.ids().get(1));
		assertThat(rows.savedAt(sg.ids().get(1))).isNull();
		assertThat(rows.items(sessionId, "proposed")).isEmpty();
		assertThat(rows.state(sessionId).status()).isEqualTo("finished");
	}

	@Test
	@DisplayName("ACT-03 V26 고친 문구로 → content는 고친 문구, original_content는 LLM 문구 / 200자 → 201, 201자·공백만 → 422 VALIDATION_FAILED, 제안 그대로 proposed")
	void editedContentIsSavedAndOriginalKept() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);

		Suggested edited = suggested(user, "문구를 고쳐 저장하는 책");
		JsonNode body = expectJson(FinishRequests.finish(user, edited.sessionId(), newKey(),
				List.of(pick(edited.ids().get(1), "오늘 저녁에 고친 문구대로 해 보기"))), 201);
		assertThat(FinishRequests.actionIds(body)).containsExactly(edited.ids().get(1));
		assertThat(FinishRequests.actionContents(body)).containsExactly("오늘 저녁에 고친 문구대로 해 보기");
		ActionRows.Item saved = rows.items(edited.sessionId(), "todo").get(0);
		assertThat(saved.publicId()).isEqualTo(edited.ids().get(1));
		assertThat(saved.content()).isEqualTo("오늘 저녁에 고친 문구대로 해 보기");
		assertThat(saved.originalContent()).isEqualTo("저장할 제안 둘");

		Suggested lengths = suggested(user, "문구 길이를 보는 책");
		String sessionId = lengths.sessionId();
		List<ActionRows.Item> before = rows.items(sessionId);

		expectError(FinishRequests.finish(user, sessionId, newKey(), List.of(pick(lengths.ids().get(0), "가".repeat(201)))),
				422, "VALIDATION_FAILED");
		expectError(FinishRequests.finish(user, sessionId, newKey(), List.of(pick(lengths.ids().get(0), "   "))), 422,
				"VALIDATION_FAILED");

		assertThat(rows.items(sessionId)).isEqualTo(before);
		assertThat(rows.items(sessionId, "proposed")).hasSize(3);
		assertThat(rows.state(sessionId).status()).isEqualTo("generated");

		String twoHundred = "나".repeat(200);
		JsonNode ok = expectJson(
				FinishRequests.finish(user, sessionId, newKey(), List.of(pick(lengths.ids().get(0), twoHundred))), 201);
		assertThat(FinishRequests.actionContents(ok)).containsExactly(twoHundred);
		ActionRows.Item long200 = rows.items(sessionId, "todo").get(0);
		assertThat(long200.content()).isEqualTo(twoHundred);
		assertThat(long200.originalContent()).isEqualTo("저장할 제안 하나");
	}

	@Test
	@DisplayName("ACT-02 V27 accept [] → 201 actions [], 모두 dismissed")
	void emptyAcceptSkips() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = suggested(user, "고르지 않고 넘기는 책");

		JsonNode body = expectJson(FinishRequests.finish(user, sg.sessionId(), newKey(), List.of()), 201);

		assertThat(body.get("actions").isArray()).isTrue();
		assertThat(body.get("actions")).isEmpty();
		assertThat(rows.items(sg.sessionId())).extracting(ActionRows.Item::status)
			.containsExactly("dismissed", "dismissed", "dismissed");
		assertThat(rows.state(sg.sessionId()).status()).isEqualTo("finished");
	}

	@Test
	@DisplayName("ACT-02 V28 다른 세션의 제안 ID, dismissed·replaced ID, 같은 ID 두 번 → 422, 상태 generated 그대로")
	void invalidAcceptIsRejected() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested other = suggested(user, "남의 제안을 빌려 줄 책");
		Suggested sg = suggested(user, "고를 것을 잘못 보내는 책");
		String sessionId = sg.sessionId();
		// replaced 하나: 앞 둘을 남기고 다시 제안
		llm().answer(Suggestion.of("셋째 자리 새 제안", "S2"));
		JsonNode regenerated = expectJson(
				RegenerateRequests.regenerate(user, sessionId, List.of(sg.ids().get(0), sg.ids().get(1))), 200);
		String replaced = sg.ids().get(2);
		List<String> proposedIds = SuggestRequests.suggestionIds(regenerated);
		assertThat(proposedIds).hasSize(3).doesNotContain(replaced);
		// dismissed 하나: generated 세션에 dismissed 행이 있는 장면은 API로 만들 수 없어 직접 넣는다(ActionRows)
		String dismissed = rows.insertItemAndGetId(sessionId, 1, "dismissed");
		List<ActionRows.Item> before = rows.items(sessionId);
		List<ActionRows.Item> otherBefore = rows.items(other.sessionId());

		List<List<Map<String, Object>>> invalid = List.of(List.of(pick(other.ids().get(0))), List.of(pick(dismissed)),
				List.of(pick(replaced)), List.of(pick(proposedIds.get(0)), pick(proposedIds.get(0))));
		for (List<Map<String, Object>> accept : invalid) {
			expectError(FinishRequests.finish(user, sessionId, newKey(), accept), 422, "VALIDATION_FAILED");
			assertThat(rows.state(sessionId).status()).as("accept %s", accept).isEqualTo("generated");
			assertThat(rows.items(sessionId)).as("accept %s", accept).isEqualTo(before);
		}
		assertThat(rows.items(other.sessionId())).isEqualTo(otherBefore);
		assertThat(rows.state(other.sessionId()).status()).isEqualTo("generated");

		// 대조: 지금 proposed인 것을 고르면 201
		JsonNode ok = expectJson(FinishRequests.finish(user, sessionId, newKey(), List.of(pick(proposedIds.get(0)))),
				201);
		assertThat(FinishRequests.actionIds(ok)).containsExactly(proposedIds.get(0));
		assertThat(rows.state(sessionId).status()).isEqualTo("finished");
	}

	@Test
	@DisplayName("ACT-02 V32 generating 세션 → 409 SUGGESTION_IN_PROGRESS / 제안이 없는 none 세션 → 409 INVALID_STATE")
	void generatingAndNoneCannotFinish() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);

		Completed generating = SuggestSetup.standard(user, worker, "제안을 만드는 중인 책");
		rows.insertStuckGenerating(generating.sessionId(), 1, clock().now(), 1);
		expectError(FinishRequests.finish(user, generating.sessionId(), newKey(), List.of()), 409,
				"SUGGESTION_IN_PROGRESS");
		assertThat(rows.state(generating.sessionId()).status()).isEqualTo("generating");
		assertThat(rows.state(generating.sessionId()).attempt()).isEqualTo(1);
		assertThat(rows.items(generating.sessionId())).isEmpty();

		Completed none = SuggestSetup.standard(user, worker, "첫 제안이 실패한 책");
		llm().failNext();
		expectError(SuggestRequests.suggest(user, none.sessionId()), 503, "ACTION_UNAVAILABLE");
		assertThat(rows.statusOrNone(none.sessionId())).isEqualTo("none");
		expectError(FinishRequests.finish(user, none.sessionId(), newKey(), List.of()), 409, "INVALID_STATE");
		assertThat(rows.statusOrNone(none.sessionId())).isEqualTo("none");
		assertThat(rows.items(none.sessionId())).isEmpty();

		// 대조: 제안을 받은 세션은 201
		Suggested sg = suggested(user, "제안을 받아 둔 책");
		expectJson(FinishRequests.finish(user, sg.sessionId(), newKey(), List.of()), 201);
	}

	@Test
	@DisplayName("ACT-02 V34 키 없음 → 422 VALIDATION_FAILED")
	void keyIsRequired() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = suggested(user, "키 없이 저장하는 책");

		expectError(FinishRequests.finishWithoutKey(user, sg.sessionId(), List.of(pick(sg.ids().get(0)))), 422,
				"VALIDATION_FAILED");
		assertThat(rows.state(sg.sessionId()).status()).isEqualTo("generated");
		assertThat(rows.items(sg.sessionId(), "proposed")).hasSize(3);
		assertThat(rows.items(sg.sessionId(), "todo")).isEmpty();

		// 대조: 키를 붙이면 201
		JsonNode ok = expectJson(
				FinishRequests.finish(user, sg.sessionId(), newKey(), List.of(pick(sg.ids().get(0)))), 201);
		assertThat(FinishRequests.actionIds(ok)).containsExactly(sg.ids().get(0));
	}

}
