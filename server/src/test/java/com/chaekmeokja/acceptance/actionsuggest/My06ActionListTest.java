package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.itemIds;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.list;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.nextCursor;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.patch;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.Comparator;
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
 * 저장한 해보기 목록(docs/work/2026-11-05-action-suggest/spec.md "GET /actions · GET /actions/{actionId}", MY-06).
 * 저장 시각은 finish를 부를 때의 시계, 완료 시각은 PATCH를 부를 때의 시계라 그사이 시계를 움직여 순서를 만든다.
 */
class My06ActionListTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	private Saved save(TestUser user, String bookId, String bookTitle, List<String> contents, int pick) {
		return ActionListRequests.save(user, dataSource, llm(), bookId, bookTitle, contents, pick);
	}

	private static void markDone(TestUser user, String actionId) {
		expectJson(patch(user, actionId, Map.of("status", "done")), 200);
	}

	private static void assertCounts(JsonNode body, int todo, int done) {
		assertThat(body.get("counts").get("todo").asInt()).isEqualTo(todo);
		assertThat(body.get("counts").get("done").asInt()).isEqualTo(done);
	}

	@Test
	@DisplayName("MY-06 V40 해볼 것 3개(저장 시각 1·2·3), 해본 것 2개(완료 시각 2·1) → todo 3·2·1 순, done 순서 맞음, counts {3, 2} / proposed·dismissed·지운 것은 목록과 counts에 없음 / 다른 사용자의 todo·done 해보기가 있어도 → 내 목록·counts·책 상세 actionCount에 없음")
	void listsSavedActionsInOrder() {
		TestUser me = signUp();
		TestUser other = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String bookA = addBook(me, "목록을 보는 책");

		Saved first = save(me, bookA, "목록을 보는 책", List.of("저장 시각 1"), 1);
		clock().advance(Duration.ofMinutes(1));
		Saved second = save(me, bookA, "목록을 보는 책", List.of("저장 시각 2"), 1);
		clock().advance(Duration.ofMinutes(1));
		Saved third = save(me, bookA, "목록을 보는 책", List.of("저장 시각 3", "완료 시각 2", "완료 시각 1"), 3);
		clock().advance(Duration.ofMinutes(1));
		markDone(me, third.savedIds().get(2)); // 완료 시각 1
		clock().advance(Duration.ofMinutes(1));
		markDone(me, third.savedIds().get(1)); // 완료 시각 2

		// 목록에 없어야 할 것: dismissed(넘김), proposed(고르는 중), 지운 것
		Saved skipped = save(me, bookA, "목록을 보는 책", List.of("넘긴 제안"), 0);
		Suggested proposed = ActionListRequests.suggest(me, dataSource, llm(), bookA, "목록을 보는 책",
				List.of("고르는 중인 제안"));
		clock().advance(Duration.ofMinutes(1));
		Saved deleted = save(me, bookA, "목록을 보는 책", List.of("지운 해보기"), 1);
		rows.deleteAction(deleted.savedIds().get(0), clock().now());

		// 다른 사용자의 todo·done
		String otherBook = addBook(other, "남이 보는 책");
		Saved others = save(other, otherBook, "남이 보는 책", List.of("남의 해볼 것", "남의 해본 것"), 2);
		markDone(other, others.savedIds().get(1));

		JsonNode todo = expectJson(list(me, "status=todo"), 200);
		assertThat(itemIds(todo)).containsExactly(third.savedIds().get(0), second.savedIds().get(0),
				first.savedIds().get(0));
		assertCounts(todo, 3, 2);
		assertThat(nextCursor(todo)).isNull();

		JsonNode byDefault = expectJson(list(me, ""), 200);
		assertThat(itemIds(byDefault)).isEqualTo(itemIds(todo));
		assertCounts(byDefault, 3, 2);

		JsonNode done = expectJson(list(me, "status=done"), 200);
		assertThat(itemIds(done)).containsExactly(third.savedIds().get(1), third.savedIds().get(2));
		assertCounts(done, 3, 2);

		List<String> hidden = new java.util.ArrayList<>();
		hidden.addAll(skipped.suggestionIds());
		hidden.addAll(proposed.suggestionIds());
		hidden.addAll(deleted.savedIds());
		hidden.addAll(others.savedIds());
		assertThat(itemIds(todo)).doesNotContainAnyElementsOf(hidden);
		assertThat(itemIds(done)).doesNotContainAnyElementsOf(hidden);

		assertThat(expectJson(ActionListRequests.book(me, bookA), 200).get("actionCount").asInt()).isEqualTo(5);

		// 대조: 다른 사용자는 자기 것만 본다
		JsonNode otherTodo = expectJson(list(other, "status=todo"), 200);
		assertThat(itemIds(otherTodo)).containsExactly(others.savedIds().get(0));
		assertCounts(otherTodo, 1, 1);
		assertThat(expectJson(ActionListRequests.book(other, otherBook), 200).get("actionCount").asInt())
			.isEqualTo(2);
	}

	@Test
	@DisplayName("MY-06 V41 limit=2 → 2개, nextCursor로 나머지 1개, 겹치거나 빠짐 없음 / saved_at이 같은 해보기 3개를 limit=2로 → id 내림차순, 2쪽에서 겹치거나 빠짐 없음(done의 done_at도 같음) / limit=51 → 422 VALIDATION_FAILED")
	void pagesWithCursor() {
		ActionRows rows = new ActionRows(dataSource);

		// 저장 시각이 다른 3개
		TestUser me = signUp();
		String book = addBook(me, "쪽을 넘기는 책");
		Saved first = save(me, book, "쪽을 넘기는 책", List.of("쪽 하나"), 1);
		clock().advance(Duration.ofMinutes(1));
		Saved second = save(me, book, "쪽을 넘기는 책", List.of("쪽 둘"), 1);
		clock().advance(Duration.ofMinutes(1));
		Saved third = save(me, book, "쪽을 넘기는 책", List.of("쪽 셋"), 1);

		JsonNode page1 = expectJson(list(me, "status=todo&limit=2"), 200);
		assertThat(itemIds(page1)).containsExactly(third.savedIds().get(0), second.savedIds().get(0));
		assertThat(nextCursor(page1)).isNotNull();
		JsonNode page2 = expectJson(list(me, "status=todo&limit=2", nextCursor(page1)), 200);
		assertThat(itemIds(page2)).containsExactly(first.savedIds().get(0));
		assertThat(nextCursor(page2)).isNull();

		// saved_at이 같은 3개: 한 번의 finish로 저장
		TestUser same = signUp();
		String sameBook = addBook(same, "같은 시각의 책");
		Saved tied = save(same, sameBook, "같은 시각의 책", List.of("같은 시각 하나", "같은 시각 둘", "같은 시각 셋"), 3);
		List<String> byIdDesc = tied.savedIds().stream()
			.sorted(Comparator.comparingLong((String id) -> rows.saved(id).id()).reversed())
			.toList();
		assertThat(tied.savedIds()).allSatisfy(id -> assertThat(rows.saved(id).savedAt()).isEqualTo(clock().now()));

		JsonNode tiedPage1 = expectJson(list(same, "status=todo&limit=2"), 200);
		assertThat(itemIds(tiedPage1)).containsExactly(byIdDesc.get(0), byIdDesc.get(1));
		JsonNode tiedPage2 = expectJson(list(same, "status=todo&limit=2", nextCursor(tiedPage1)), 200);
		assertThat(itemIds(tiedPage2)).containsExactly(byIdDesc.get(2));
		assertThat(nextCursor(tiedPage2)).isNull();

		// done_at이 같은 3개: 시계를 움직이지 않고 셋 다 done으로
		clock().advance(Duration.ofMinutes(1));
		for (String id : tied.savedIds()) {
			markDone(same, id);
		}
		JsonNode donePage1 = expectJson(list(same, "status=done&limit=2"), 200);
		assertThat(itemIds(donePage1)).containsExactly(byIdDesc.get(0), byIdDesc.get(1));
		JsonNode donePage2 = expectJson(list(same, "status=done&limit=2", nextCursor(donePage1)), 200);
		assertThat(itemIds(donePage2)).containsExactly(byIdDesc.get(2));
		assertThat(nextCursor(donePage2)).isNull();

		expectError(list(me, "status=todo&limit=51"), 422, "VALIDATION_FAILED");
		// 대조: limit=50은 된다
		JsonNode fifty = expectJson(list(me, "status=todo&limit=50"), 200);
		assertThat(itemIds(fifty)).hasSize(3);
	}

	@Test
	@DisplayName("MY-06 V42 bookId=책A → 책A 것만, counts도 책A만 / 남의 책 ID → 404 / status=proposed → 422")
	void filtersByBook() {
		TestUser me = signUp();
		TestUser other = signUp();
		String bookA = addBook(me, "걸러 보는 책A");
		String bookB = addBook(me, "걸러 보는 책B");
		String othersBook = addBook(other, "남의 책");

		Saved a = save(me, bookA, "걸러 보는 책A", List.of("책A 해볼 것", "책A 해본 것"), 2);
		markDone(me, a.savedIds().get(1));
		clock().advance(Duration.ofMinutes(1));
		Saved b = save(me, bookB, "걸러 보는 책B", List.of("책B 해볼 것"), 1);

		JsonNode todoA = expectJson(list(me, "status=todo&bookId=" + bookA), 200);
		assertThat(itemIds(todoA)).containsExactly(a.savedIds().get(0));
		assertCounts(todoA, 1, 1);
		JsonNode doneA = expectJson(list(me, "status=done&bookId=" + bookA), 200);
		assertThat(itemIds(doneA)).containsExactly(a.savedIds().get(1));
		assertCounts(doneA, 1, 1);

		// 대조: bookId 없이는 두 책 모두
		JsonNode all = expectJson(list(me, "status=todo"), 200);
		assertThat(itemIds(all)).containsExactly(b.savedIds().get(0), a.savedIds().get(0));
		assertCounts(all, 2, 1);

		expectError(list(me, "bookId=" + othersBook), 404, "NOT_FOUND");
		expectError(list(me, "status=proposed"), 422, "VALIDATION_FAILED");
	}

}
