package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteActionSetup.action;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteActionSetup.actions;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteActionSetup.regenerate;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteActionSetup.suggest;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteActionSetup.suggestion;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteActionSetup.summary;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.byId;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.delete;
import static com.chaekmeokja.acceptance.highlightmysentences.My05DeleteRequests.ids;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.highlightmysentences.My05DeleteActionSetup.Suggested;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Request;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-05 지운 문장이 출처인 해보기(docs/work/2026-11-05-highlight-my-sentences/spec.md "DELETE /highlights/{highlightId}"의
 * "해보기 출처"). 해보기는 그대로 있고, 출처 줄은 지운 문장이면 {@code highlightId}·{@code text}가 null, 책 제목·쪽수는 남고
 * {@code deleted: true}다. 지운 문장은 다시 제안의 LLM 입력에도 없다.
 */
class My05DeleteActionSourceTest extends ActionLlmTest {

	private static final String BOOK_TITLE = "출처가 지워지는 책";

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("MY-05 V44 출처 2개(hl1·hl2)인 해보기에서 hl1을 지움 → 해보기 상세·목록에 그대로, hl1 줄 deleted: true·highlightId: null·text: null·bookTitle·page, hl2 줄 deleted: false와 글 그대로. 제안 응답·요약도 같은 규칙")
	void deletedSourceShowsAsDeleted() {
		WorkerResults worker = new WorkerResults(dataSource);
		MySentenceRows rows = new MySentenceRows(dataSource);
		TestUser user = signUp();
		String bookId = MySentenceSetup.addBook(user, BOOK_TITLE);
		List<String> texts = List.of("첫째 출처 문장", "둘째 출처 문장");

		// 저장한 해보기(finished 세션)와, 제안만 받아 둔 세션(generated) 둘 다 hl1·hl2가 출처다
		Suggested saved = My05DeleteActionSetup.suggested(user, worker, rows, llm(), bookId, texts,
				Suggestion.of("두 문장으로 해 보기", "S1", "S2"));
		String actionId = My05DeleteActionSetup.finish(user, saved.sessionId(), saved.suggestionIds()).get(0);
		List<String> otherTexts = List.of("셋째 출처 문장", "넷째 출처 문장");
		Suggested proposed = My05DeleteActionSetup.suggested(user, worker, rows, llm(), bookId, otherTexts,
				Suggestion.of("아직 고르지 않은 제안", "S1", "S2"));

		delete(user, saved.highlightIds().get(0)).expectStatus().isEqualTo(204);
		delete(user, proposed.highlightIds().get(0)).expectStatus().isEqualTo(204);

		// 해보기 상세
		JsonNode detail = expectJson(action(user, actionId), 200);
		assertThat(detail.get("content").asString()).isEqualTo("두 문장으로 해 보기");
		assertSources(detail.get("sources"), saved.highlightIds().get(1), texts.get(1));

		// 해보기 목록
		JsonNode list = expectJson(actions(user), 200);
		assertThat(ids(list.get("items"))).containsExactly(actionId);
		assertSources(byId(list.get("items"), actionId).get("sources"), saved.highlightIds().get(1), texts.get(1));

		// 제안 응답: 마친 세션
		JsonNode finished = expectJson(suggest(user, saved.sessionId()), 200);
		assertThat(finished.get("status").asString()).isEqualTo("finished");
		JsonNode savedSuggestion = suggestion(finished, actionId);
		assertThat(savedSuggestion).isNotNull();
		assertSources(savedSuggestion.get("sources"), saved.highlightIds().get(1), texts.get(1));

		// 제안 응답: 제안만 받아 둔 세션(LLM을 다시 부르지 않고 저장된 제안을 준다)
		int callsBefore = llm().calls();
		JsonNode generated = expectJson(suggest(user, proposed.sessionId()), 200);
		assertThat(llm().calls()).isEqualTo(callsBefore);
		JsonNode proposedSuggestion = suggestion(generated, proposed.suggestionIds().get(0));
		assertThat(proposedSuggestion).isNotNull();
		assertSources(proposedSuggestion.get("sources"), proposed.highlightIds().get(1), otherTexts.get(1));

		// 요약: 해보기는 그대로 있다(요약 항목은 {id, content}이고 출처 줄이 없다)
		JsonNode summaryBody = expectJson(summary(user, saved.sessionId()), 200);
		assertThat(ids(summaryBody.get("actions"))).containsExactly(actionId);
		assertThat(summaryBody.get("actions").get(0).get("content").asString()).isEqualTo("두 문장으로 해 보기");
	}

	/** 출처 두 줄: 첫 줄은 지운 문장, 둘째 줄은 남은 문장 */
	private static void assertSources(JsonNode sources, String keptId, String keptText) {
		assertThat(sources).hasSize(2);
		JsonNode gone = sources.get(0);
		assertThat(gone.has("highlightId")).isTrue();
		assertThat(gone.get("highlightId").isNull()).isTrue();
		assertThat(gone.has("text")).isTrue();
		assertThat(gone.get("text").isNull()).isTrue();
		assertThat(gone.get("bookTitle").asString()).isEqualTo(BOOK_TITLE);
		assertThat(gone.get("page").asInt()).isEqualTo(158);
		assertThat(gone.get("deleted").isBoolean()).isTrue();
		assertThat(gone.get("deleted").asBoolean()).isTrue();

		JsonNode kept = sources.get(1);
		assertThat(kept.get("highlightId").asString()).isEqualTo(keptId);
		assertThat(kept.get("text").asString()).isEqualTo(keptText);
		assertThat(kept.get("bookTitle").asString()).isEqualTo(BOOK_TITLE);
		assertThat(kept.get("page").asInt()).isEqualTo(158);
		assertThat(kept.get("deleted").isBoolean()).isTrue();
		assertThat(kept.get("deleted").asBoolean()).isFalse();
	}

	@Test
	@DisplayName("MY-05 V45 지운 문장은 다시 제안의 LLM 입력에 없다. 대조: 지우지 않은 문장은 있다")
	void deletedSentenceIsNotInRegenerateInput() {
		WorkerResults worker = new WorkerResults(dataSource);
		MySentenceRows rows = new MySentenceRows(dataSource);
		TestUser user = signUp();
		String bookId = MySentenceSetup.addBook(user, BOOK_TITLE);
		List<String> texts = List.of("다시 제안 전에 지울 문장", "다시 제안에 남을 첫 문장", "다시 제안에 남을 둘째 문장");
		Suggested s = My05DeleteActionSetup.suggested(user, worker, rows, llm(), bookId, texts,
				Suggestion.of("바꿀 제안", "S1", "S2"), Suggestion.of("남길 제안", "S3"));
		assertThat(llm().lastRequest().sentences()).containsExactlyElementsOf(texts);

		delete(user, s.highlightIds().get(0)).expectStatus().isEqualTo(204);

		llm().answer(Suggestion.of("새 제안", "S1"));
		expectJson(regenerate(user, s.sessionId(), List.of(s.suggestionIds().get(1))), 200);
		Request input = llm().lastRequest();
		assertThat(input.sentences()).containsExactly(texts.get(1), texts.get(2));
		assertThat(input.allTexts()).noneMatch(t -> t.contains(texts.get(0)));
	}

}
