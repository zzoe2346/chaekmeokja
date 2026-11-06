package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Saved;
import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Suggested;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 책을 지우면 그 책 세션의 해보기 행도 지운다(docs/work/2026-11-05-action-suggest/spec.md "다른 모듈에 채우는 것"의 책 지우기,
 * LIB-05). 두 책 모두 저장까지 마친 세션(해보기와 출처 연결)과 고르다 만 세션({@code proposed} 제안과 상태 행)을 하나씩 둔다.
 * 지우면 세션 행이 사라지므로 지우기 전에 내부 ID를 잡아 두고 그것으로 센다({@link PendingRows}).
 */
class Lib05BookDeleteActionsTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	/** 한 책의 세션 내부 ID와 그 세션들의 해보기 내부 ID */
	private record BookRows(List<Long> sessionIds, List<Long> itemIds) {
	}

	private BookRows prepare(TestUser user, PendingRows rows, String bookId, String title) {
		Saved saved = ActionListRequests.save(user, dataSource, llm(), bookId, title,
				List.of(title + " 해볼 것", title + " 또 해볼 것", title + " 넘긴 것"), 2);
		Suggested open = ActionListRequests.suggest(user, dataSource, llm(), bookId, title,
				List.of(title + " 고르다 만 것", title + " 또 고르다 만 것"));
		List<Long> sessions = List.of(rows.sessionId(saved.sessionId()), rows.sessionId(open.sessionId()));
		List<Long> items = new ArrayList<>();
		sessions.forEach(s -> items.addAll(rows.itemIds(s)));
		return new BookRows(sessions, items);
	}

	private static int items(PendingRows rows, BookRows book) {
		return book.sessionIds().stream().mapToInt(rows::items).sum();
	}

	private static int states(PendingRows rows, BookRows book) {
		return book.sessionIds().stream().mapToInt(rows::states).sum();
	}

	@Test
	@DisplayName("LIB-05 V53 해보기가 있는 책 삭제 → 204, 그 책 세션의 action_items·action_sources·action_suggestion_states 행 없음 / 다른 책의 행 그대로")
	void deleteBookRemovesActionRows() {
		TestUser me = signUp();
		PendingRows rows = new PendingRows(dataSource);

		String deletedBook = addBook(me, "해보기와 함께 지울 책");
		BookRows deleted = prepare(me, rows, deletedBook, "해보기와 함께 지울 책");
		String keptBook = addBook(me, "해보기를 남길 책");
		BookRows kept = prepare(me, rows, keptBook, "해보기를 남길 책");

		// 준비 확인: 지울 책에도 세 표의 행이 있다
		assertThat(items(rows, deleted)).isEqualTo(5);
		assertThat(rows.sources(deleted.itemIds())).isPositive();
		assertThat(states(rows, deleted)).isEqualTo(2);
		int keptItems = items(rows, kept);
		int keptSources = rows.sources(kept.itemIds());
		assertThat(keptItems).isEqualTo(5);
		assertThat(keptSources).isPositive();
		assertThat(states(rows, kept)).isEqualTo(2);

		LibraryRequests.deleteBook(me, deletedBook).expectStatus().isNoContent();

		assertThat(items(rows, deleted)).isZero();
		assertThat(rows.sources(deleted.itemIds())).isZero();
		assertThat(states(rows, deleted)).isZero();

		assertThat(items(rows, kept)).isEqualTo(keptItems);
		assertThat(rows.itemIds(kept.sessionIds().get(0))).hasSize(3);
		assertThat(rows.sources(kept.itemIds())).isEqualTo(keptSources);
		assertThat(states(rows, kept)).isEqualTo(2);
	}

}
