package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.detail;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.patch;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Saved;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestClock;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 해보기 상세(docs/work/2026-11-05-action-suggest/spec.md "GET /actions · GET /actions/{actionId}", MY-07).
 * 문장 고치기 API(MY-05)가 아직 없어 고친 문장은 {@link ActionRows#editHighlight}로, 해보기 지우기(MY-09)는 다음 단위라
 * {@link ActionRows#deleteAction}으로 만든다.
 */
class My07ActionDetailTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	private Saved save(TestUser user, String bookId, String bookTitle, List<String> contents, int pick) {
		return ActionListRequests.save(user, dataSource, llm(), bookId, bookTitle, contents, pick);
	}

	@Test
	@DisplayName("MY-07 V43 상세 → 문구, savedAt, doneAt, sources의 글·책 제목·쪽수 / 고친 문장(edited_text)이면 그 글")
	void detailShowsSources() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String book = addBook(me, "출처를 보는 책");
		Saved saved = save(me, book, "출처를 보는 책", List.of("출처 두 문장으로 해 보기"), 1);
		String actionId = saved.savedIds().get(0);

		JsonNode body = expectJson(detail(me, actionId), 200);
		assertThat(body.get("id").asString()).isEqualTo(actionId);
		assertThat(body.get("content").asString()).isEqualTo("출처 두 문장으로 해 보기");
		assertThat(body.get("status").asString()).isEqualTo("todo");
		assertThat(Instant.parse(body.get("savedAt").asString())).isEqualTo(TestClock.START);
		assertThat(body.get("doneAt").isNull()).isTrue();
		JsonNode sources = body.get("sources");
		assertThat(sources).hasSize(2);
		for (int i = 0; i < 2; i++) {
			JsonNode source = sources.get(i);
			assertThat(source.get("highlightId").asString()).isEqualTo(saved.highlightIds().get(i));
			assertThat(source.get("text").asString()).isEqualTo(saved.texts().get(i));
			assertThat(source.get("bookTitle").asString()).isEqualTo("출처를 보는 책");
			assertThat(source.get("page").asInt()).isEqualTo(158);
		}

		rows.editHighlight(saved.highlightIds().get(1), "고쳐 둔 둘째 문장");
		JsonNode edited = expectJson(detail(me, actionId), 200);
		assertThat(edited.get("sources").get(0).get("text").asString()).isEqualTo(saved.texts().get(0));
		assertThat(edited.get("sources").get(1).get("text").asString()).isEqualTo("고쳐 둔 둘째 문장");

		clock().advance(Duration.ofMinutes(5));
		expectJson(patch(me, actionId, Map.of("status", "done")), 200);
		JsonNode done = expectJson(detail(me, actionId), 200);
		assertThat(done.get("status").asString()).isEqualTo("done");
		assertThat(Instant.parse(done.get("doneAt").asString())).isEqualTo(TestClock.START.plus(Duration.ofMinutes(5)));
		assertThat(Instant.parse(done.get("savedAt").asString())).isEqualTo(TestClock.START);
	}

	@Test
	@DisplayName("MY-07 V44 dismissed 제안 ID·지운 해보기 상세 → 404")
	void dismissedAndDeletedAreHidden() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String book = addBook(me, "숨은 해보기의 책");
		Saved saved = save(me, book, "숨은 해보기의 책", List.of("남길 해보기", "지울 해보기", "넘긴 제안"), 2);
		String dismissed = saved.suggestionIds().get(2);
		assertThat(rows.saved(dismissed).status()).isEqualTo("dismissed");

		expectError(detail(me, dismissed), 404, "NOT_FOUND");

		String deleted = saved.savedIds().get(1);
		rows.deleteAction(deleted, clock().now());
		expectError(detail(me, deleted), 404, "NOT_FOUND");

		// 대조: 저장하고 지우지 않은 것은 200
		JsonNode kept = expectJson(detail(me, saved.savedIds().get(0)), 200);
		assertThat(kept.get("content").asString()).isEqualTo("남길 해보기");
	}

}
