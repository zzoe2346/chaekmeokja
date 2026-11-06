package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.detail;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.patch;
import static com.chaekmeokja.acceptance.actionsuggest.DeleteRequests.delete;
import static com.chaekmeokja.acceptance.actionsuggest.DeleteRequests.restore;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Saved;
import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Suggested;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 해보기 PATCH·DELETE·restore의 대상(docs/work/2026-11-05-action-suggest/spec.md "PATCH /actions/{actionId}",
 * "DELETE /actions/{actionId} · POST /actions/{actionId}/restore", MY-08·09). 저장하지 않은 제안, 지운 해보기, 남의 해보기는
 * 404이고 행은 바뀌지 않는다. 행은 {@link ActionRows#saved}로 본다.
 */
class My09ActionAccessTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("MY-09 V47 proposed 제안에 PATCH → 404, 상태 그대로 / proposed·dismissed 제안에 DELETE·restore → 404, 상태 그대로 / 지운 해보기에 PATCH → 404, 내용 그대로")
	void unsavedAndDeletedAreNotTargets() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);

		// proposed: 제안만 받은 세션
		String proposedBook = addBook(me, "고르는 중인 책");
		Suggested suggested = ActionListRequests.suggest(me, dataSource, llm(), proposedBook, "고르는 중인 책",
				List.of("고르는 중인 제안"));
		String proposed = suggested.suggestionIds().get(0);
		ActionRows.Saved proposedBefore = rows.saved(proposed);
		assertThat(proposedBefore.status()).isEqualTo("proposed");

		expectError(patch(me, proposed, Map.of("content", "고르기 전에 고침")), 404, "NOT_FOUND");
		expectError(patch(me, proposed, Map.of("status", "done")), 404, "NOT_FOUND");
		assertThat(rows.saved(proposed)).isEqualTo(proposedBefore);
		expectError(delete(me, proposed), 404, "NOT_FOUND");
		assertThat(rows.saved(proposed)).isEqualTo(proposedBefore);
		expectError(restore(me, proposed), 404, "NOT_FOUND");
		assertThat(rows.saved(proposed)).isEqualTo(proposedBefore);

		// dismissed와 저장한 것: 둘 중 하나만 고른 세션
		String savedBook = addBook(me, "고른 것과 넘긴 것의 책");
		Saved saved = ActionListRequests.save(me, dataSource, llm(), savedBook, "고른 것과 넘긴 것의 책",
				List.of("저장한 해보기", "넘긴 제안"), 1);
		String dismissed = saved.suggestionIds().get(1);
		ActionRows.Saved dismissedBefore = rows.saved(dismissed);
		assertThat(dismissedBefore.status()).isEqualTo("dismissed");

		expectError(delete(me, dismissed), 404, "NOT_FOUND");
		assertThat(rows.saved(dismissed)).isEqualTo(dismissedBefore);
		expectError(restore(me, dismissed), 404, "NOT_FOUND");
		assertThat(rows.saved(dismissed)).isEqualTo(dismissedBefore);

		// 지운 해보기에 PATCH → 404, 내용 그대로
		String action = saved.savedIds().get(0);
		delete(me, action).expectStatus().isEqualTo(204);
		ActionRows.Saved deletedBefore = rows.saved(action);
		assertThat(deletedBefore.deletedAt()).isNotNull();
		clock().advance(Duration.ofMinutes(1));
		expectError(patch(me, action, Map.of("content", "지운 뒤 고침")), 404, "NOT_FOUND");
		expectError(patch(me, action, Map.of("status", "done")), 404, "NOT_FOUND");
		assertThat(rows.saved(action)).isEqualTo(deletedBefore);

		// 대조: 되살린 뒤에는 같은 해보기에 PATCH → 200
		expectJson(restore(me, action), 200);
		JsonNode patched = expectJson(patch(me, action, Map.of("content", "되살린 뒤 고침")), 200);
		assertThat(patched.get("content").asString()).isEqualTo("되살린 뒤 고침");
	}

	@Test
	@DisplayName("MY-09 V55 (위험: 권한) 남의 해보기에 상세·PATCH·DELETE·restore → 404, 남의 행 그대로 / 내 것 → 200·204")
	void othersActionsAreHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String bookId = addBook(owner, "주인만 보는 책");
		Saved saved = ActionListRequests.save(owner, dataSource, llm(), bookId, "주인만 보는 책",
				List.of("주인의 해보기"), 1);
		String action = saved.savedIds().get(0);
		ActionRows.Saved before = rows.saved(action);

		expectError(detail(stranger, action), 404, "NOT_FOUND");
		expectError(patch(stranger, action, Map.of("content", "남이 고침")), 404, "NOT_FOUND");
		expectError(patch(stranger, action, Map.of("status", "done")), 404, "NOT_FOUND");
		expectError(delete(stranger, action), 404, "NOT_FOUND");
		assertThat(rows.saved(action)).isEqualTo(before);

		// 주인이 지운 것을 남이 되살리려 함 → 404, 지운 채 그대로
		delete(owner, action).expectStatus().isEqualTo(204);
		ActionRows.Saved deleted = rows.saved(action);
		assertThat(deleted.deletedAt()).isNotNull();
		expectError(restore(stranger, action), 404, "NOT_FOUND");
		assertThat(rows.saved(action)).isEqualTo(deleted);

		// 대조: 주인은 200·204
		JsonNode restored = expectJson(restore(owner, action), 200);
		assertThat(restored.get("id").asString()).isEqualTo(action);
		assertThat(rows.saved(action).deletedAt()).isNull();
		JsonNode shown = expectJson(detail(owner, action), 200);
		assertThat(shown.get("content").asString()).isEqualTo("주인의 해보기");
		JsonNode patched = expectJson(patch(owner, action, Map.of("content", "주인이 고침")), 200);
		assertThat(patched.get("content").asString()).isEqualTo("주인이 고침");
		delete(owner, action).expectStatus().isEqualTo(204);
		assertThat(rows.saved(action).deletedAt()).isNotNull();
	}

}
