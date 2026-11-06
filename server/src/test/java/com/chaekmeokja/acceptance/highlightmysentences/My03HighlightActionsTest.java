package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.My03HighlightDetailRequests.detail;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-03 문장 상세의 해보기: 이 문장이 출처인 저장한 해보기({@code todo}·{@code done}, 지운 것 빼고), {@code saved_at} 내림차순
 * (docs/work/2026-11-05-highlight-my-sentences/spec.md "GET /highlights/{highlightId}"). 해보기는 제안 LLM을 거쳐 만들므로
 * {@link ActionLlmTest}를 바탕으로 한다.
 */
class My03HighlightActionsTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("MY-03 V18 이 문장이 출처인 해보기 todo 1·done 1·proposed 1·dismissed 1·지운 것 1 → actions에 todo·done 둘만, saved_at 내림차순")
	void showsSavedActionsOfThisSentence() {
		WorkerResults worker = new WorkerResults(dataSource);
		MySentenceRows rows = new MySentenceRows(dataSource);
		My03ActionSetup actions = new My03ActionSetup(dataSource);
		TestUser user = signUp();
		String bookId = MySentenceSetup.addBook(user, "해보기가 달린 책");
		Completed c = MySentenceSetup.complete(user, worker, bookId,
				Page.of("해보기의 출처 문장", "해보기가 없는 옆 문장"));
		String source = rows.confirmed(c.sessionId(), "해보기의 출처 문장");
		String sibling = rows.confirmed(c.sessionId(), "해보기가 없는 옆 문장");

		List<String> saved = actions.saveAllFromFirstSentence(user, llm(), c.sessionId(), source,
				List.of("먼저 저장한 해볼 것", "해 본 것", "지운 해볼 것"));
		String todo = saved.get(0);
		String done = saved.get(1);
		String deleted = saved.get(2);
		actions.markDone(user, done);
		actions.delete(user, deleted);

		Instant now = clock().now();
		actions.setSavedAt(todo, now.minus(Duration.ofMinutes(20)));
		actions.setSavedAt(done, now.minus(Duration.ofMinutes(10)));
		actions.setSavedAt(deleted, now.minus(Duration.ofMinutes(5)));
		actions.insertUnsaved(c.sessionId(), source, 1, "proposed", "아직 고르지 않은 제안", now);
		actions.insertUnsaved(c.sessionId(), source, 2, "dismissed", "넘긴 제안", now);

		JsonNode body = expectJson(detail(user, source), 200);
		List<String> ids = new ArrayList<>();
		List<String> statuses = new ArrayList<>();
		List<String> contents = new ArrayList<>();
		body.get("actions").forEach(a -> {
			ids.add(a.get("id").asString());
			statuses.add(a.get("status").asString());
			contents.add(a.get("content").asString());
		});
		assertThat(ids).containsExactly(done, todo);
		assertThat(statuses).containsExactly("done", "todo");
		assertThat(contents).containsExactly("해 본 것", "먼저 저장한 해볼 것");

		// 대조: 같은 세션이어도 출처가 아닌 문장에는 해보기가 없다
		assertThat(expectJson(detail(user, sibling), 200).get("actions")).isEmpty();
	}

}
