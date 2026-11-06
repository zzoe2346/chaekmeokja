package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.book;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.patch;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Saved;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 책 상세의 {@code actionCount}(docs/work/2026-11-05-action-suggest/spec.md "다른 모듈에 채우는 것", LIB-04).
 * 해보기 지우기 API(MY-09)는 다음 단위라 지운 해보기는 {@link ActionRows#deleteAction}으로 만든다.
 */
class Lib04ActionCountTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	private Saved save(TestUser user, String bookId, String bookTitle, List<String> contents, int pick) {
		return ActionListRequests.save(user, dataSource, llm(), bookId, bookTitle, contents, pick);
	}

	@Test
	@DisplayName("LIB-04 V52 책A에 저장 2개(하나 done), dismissed 1개, 지운 것 1개 → actionCount: 2 / 다른 책 → 0")
	void countsSavedActionsOfBook() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String bookA = addBook(me, "해보기를 세는 책A");
		String bookB = addBook(me, "넘기기만 한 책B");
		String bookC = addBook(me, "아무것도 없는 책C");

		// 책A: 저장 2개(하나 done), dismissed 1개
		Saved a = save(me, bookA, "해보기를 세는 책A", List.of("책A 해볼 것", "책A 해본 것", "책A 넘긴 것"), 2);
		expectJson(patch(me, a.savedIds().get(1), Map.of("status", "done")), 200);
		assertThat(rows.saved(a.suggestionIds().get(2)).status()).isEqualTo("dismissed");
		// 책A: 지운 것 1개(제안 하나만 받아 저장하고 지움)
		Saved gone = save(me, bookA, "해보기를 세는 책A", List.of("책A 지운 것"), 1);
		rows.deleteAction(gone.savedIds().get(0), clock().now());
		// 책B: 넘기기만 해 dismissed만 있음
		save(me, bookB, "넘기기만 한 책B", List.of("책B 넘긴 것"), 0);

		assertThat(expectJson(book(me, bookA), 200).get("actionCount").asInt()).isEqualTo(2);
		assertThat(expectJson(book(me, bookB), 200).get("actionCount").asInt()).isEqualTo(0);
		assertThat(expectJson(book(me, bookC), 200).get("actionCount").asInt()).isEqualTo(0);
	}

}
