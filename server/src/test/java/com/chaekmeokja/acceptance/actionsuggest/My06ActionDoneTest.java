package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.itemIds;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.list;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.patch;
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
 * 해보기 완료 표시와 되돌리기(docs/work/2026-11-05-action-suggest/spec.md "PATCH /actions/{actionId}", MY-06).
 * {@code done_at}은 응답의 {@code doneAt}과 DB({@link ActionRows#saved})로 함께 본다.
 */
class My06ActionDoneTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("MY-06 V45 done으로 → done_at = 지금, 목록 done에 / todo로 → done_at: null / 이미 done인데 다시 done → done_at 그대로")
	void marksDoneAndBack() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String book = addBook(me, "해 본 것을 표시하는 책");
		Saved saved = ActionListRequests.save(me, dataSource, llm(), book, "해 본 것을 표시하는 책",
				List.of("오늘 해 볼 것"), 1);
		String id = saved.savedIds().get(0);

		clock().advance(Duration.ofMinutes(1));
		Instant firstDone = TestClock.START.plus(Duration.ofMinutes(1));
		JsonNode done = expectJson(patch(me, id, Map.of("status", "done")), 200);
		assertThat(done.get("status").asString()).isEqualTo("done");
		assertThat(Instant.parse(done.get("doneAt").asString())).isEqualTo(firstDone);
		assertThat(rows.saved(id).status()).isEqualTo("done");
		assertThat(rows.saved(id).doneAt()).isEqualTo(firstDone);
		assertThat(itemIds(expectJson(list(me, "status=done"), 200))).containsExactly(id);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).isEmpty();

		clock().advance(Duration.ofMinutes(1));
		JsonNode todo = expectJson(patch(me, id, Map.of("status", "todo")), 200);
		assertThat(todo.get("status").asString()).isEqualTo("todo");
		assertThat(todo.get("doneAt").isNull()).isTrue();
		assertThat(rows.saved(id).status()).isEqualTo("todo");
		assertThat(rows.saved(id).doneAt()).isNull();
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(id);
		assertThat(itemIds(expectJson(list(me, "status=done"), 200))).isEmpty();

		clock().advance(Duration.ofMinutes(1));
		Instant secondDone = TestClock.START.plus(Duration.ofMinutes(3));
		expectJson(patch(me, id, Map.of("status", "done")), 200);
		assertThat(rows.saved(id).doneAt()).isEqualTo(secondDone);
		clock().advance(Duration.ofMinutes(1));
		JsonNode again = expectJson(patch(me, id, Map.of("status", "done")), 200);
		assertThat(again.get("status").asString()).isEqualTo("done");
		assertThat(Instant.parse(again.get("doneAt").asString())).isEqualTo(secondDone);
		assertThat(rows.saved(id).doneAt()).isEqualTo(secondDone);
	}

}
