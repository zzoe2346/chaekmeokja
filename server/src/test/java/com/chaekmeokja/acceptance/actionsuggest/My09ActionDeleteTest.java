package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.book;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.detail;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.itemIds;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.list;
import static com.chaekmeokja.acceptance.actionsuggest.DeleteRequests.delete;
import static com.chaekmeokja.acceptance.actionsuggest.DeleteRequests.restore;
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
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 해보기 지우기와 되살리기(docs/work/2026-11-05-action-suggest/spec.md "DELETE /actions/{actionId} ·
 * POST /actions/{actionId}/restore", MY-09). {@code deleted_at}은 API에 나오지 않아 {@link ActionRows#saved}로 본다.
 * 시계는 액세스 토큰 수명(1시간) 안에서만 움직인다.
 */
class My09ActionDeleteTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	private Saved save(TestUser user, String bookId, String bookTitle, List<String> contents, int pick) {
		return ActionListRequests.save(user, dataSource, llm(), bookId, bookTitle, contents, pick);
	}

	@Test
	@DisplayName("MY-09 V48 지움 → 204, 목록·상세·actionCount에서 빠짐, 출처 highlights 행 그대로 / 다시 지움 → 204, deleted_at 그대로")
	void deleteHidesActionAndKeepsHighlights() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String bookId = addBook(me, "해보기를 지우는 책");
		Saved saved = save(me, bookId, "해보기를 지우는 책", List.of("남길 해보기", "지울 해보기"), 2);
		String kept = saved.savedIds().get(0);
		String gone = saved.savedIds().get(1);
		List<Map<String, Object>> highlightsBefore = rows.highlights(saved.sessionId());

		clock().advance(Duration.ofMinutes(1));
		Instant deletedAt = clock().now();
		delete(me, gone).expectStatus().isEqualTo(204);

		assertThat(rows.saved(gone).deletedAt()).isEqualTo(deletedAt);
		JsonNode todo = expectJson(list(me, "status=todo"), 200);
		assertThat(itemIds(todo)).containsExactly(kept);
		assertThat(todo.get("counts").get("todo").asInt()).isEqualTo(1);
		expectError(detail(me, gone), 404, "NOT_FOUND");
		assertThat(expectJson(book(me, bookId), 200).get("actionCount").asInt()).isEqualTo(1);
		assertThat(rows.highlights(saved.sessionId())).isEqualTo(highlightsBefore);
		// 대조: 지우지 않은 것은 그대로 보인다
		assertThat(expectJson(detail(me, kept), 200).get("content").asString()).isEqualTo("남길 해보기");

		clock().advance(Duration.ofMinutes(2));
		delete(me, gone).expectStatus().isEqualTo(204);
		assertThat(rows.saved(gone).deletedAt()).isEqualTo(deletedAt);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(kept);
		assertThat(rows.highlights(saved.sessionId())).isEqualTo(highlightsBefore);
	}

	@Test
	@DisplayName("MY-09 V49 9분 59초 뒤 restore → 200, 목록 같은 자리(saved_at 그대로) / 정확히 10분 0초·10분 1초 뒤 → 410 RESTORE_EXPIRED, 여전히 빠짐 / 지우지 않은 것 restore → 200 그대로")
	void restoreWithinTenMinutes() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String bookId = addBook(me, "해보기를 되살리는 책");
		// 저장 시각이 1분씩 다른 해볼 것 셋: 목록은 c·b·a 순
		String a = save(me, bookId, "해보기를 되살리는 책", List.of("가장 먼저 저장"), 1).savedIds().get(0);
		clock().advance(Duration.ofMinutes(1));
		String b = save(me, bookId, "해보기를 되살리는 책", List.of("가운데 저장"), 1).savedIds().get(0);
		clock().advance(Duration.ofMinutes(1));
		String c = save(me, bookId, "해보기를 되살리는 책", List.of("가장 나중 저장"), 1).savedIds().get(0);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(c, b, a);
		Instant bSavedAt = rows.saved(b).savedAt();

		// 9분 59초 뒤 되살림
		delete(me, b).expectStatus().isEqualTo(204);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(c, a);
		clock().advance(Duration.ofMinutes(9).plusSeconds(59));
		JsonNode restored = expectJson(restore(me, b), 200);
		assertThat(restored.get("id").asString()).isEqualTo(b);
		assertThat(restored.get("content").asString()).isEqualTo("가운데 저장");
		assertThat(restored.get("status").asString()).isEqualTo("todo");
		assertThat(Instant.parse(restored.get("savedAt").asString())).isEqualTo(bSavedAt);
		assertThat(rows.saved(b).deletedAt()).isNull();
		assertThat(rows.saved(b).savedAt()).isEqualTo(bSavedAt);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(c, b, a);
		expectJson(detail(me, b), 200);

		// 정확히 10분 0초 뒤, 그리고 10분 1초 뒤 → 410
		Instant deletedAgain = clock().now();
		delete(me, b).expectStatus().isEqualTo(204);
		clock().advance(Duration.ofMinutes(10));
		expectError(restore(me, b), 410, "RESTORE_EXPIRED");
		assertThat(rows.saved(b).deletedAt()).isEqualTo(deletedAgain);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(c, a);
		clock().advance(Duration.ofSeconds(1));
		expectError(restore(me, b), 410, "RESTORE_EXPIRED");
		assertThat(rows.saved(b).deletedAt()).isEqualTo(deletedAgain);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(c, a);
		expectError(detail(me, b), 404, "NOT_FOUND");

		// 지우지 않은 것 restore → 200, 바뀌지 않음
		ActionRows.Saved cBefore = rows.saved(c);
		JsonNode untouched = expectJson(restore(me, c), 200);
		assertThat(untouched.get("id").asString()).isEqualTo(c);
		assertThat(untouched.get("content").asString()).isEqualTo("가장 나중 저장");
		assertThat(untouched.get("status").asString()).isEqualTo("todo");
		assertThat(rows.saved(c)).isEqualTo(cBefore);
		assertThat(itemIds(expectJson(list(me, "status=todo"), 200))).containsExactly(c, a);
	}

}
