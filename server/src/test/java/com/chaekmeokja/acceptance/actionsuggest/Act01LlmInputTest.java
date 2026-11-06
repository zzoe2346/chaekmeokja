package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Request;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.LogCapture;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * LLM에 무엇을 보내는지(docs/work/2026-11-05-action-suggest/spec.md "LLM 입력과 검증", Decisions "외부로 가는 글"·"로그").
 * 입력은 가짜 LLM이 받은 것({@link Request})으로 본다.
 */
class Act01LlmInputTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-01 P-ACT-01 V6 같은 사용자의 다른 마친 세션에 문장이 있어도 → LLM 입력에는 이 세션 문장만")
	void onlyThisSessionsSentences() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		SuggestSetup.standard(user, worker, "먼저 읽은 책");
		Completed s = SuggestSetup.standard(user, worker, "나중에 읽은 책");
		llm().answer(Suggestion.of("오늘 배운 것 하나 말해 보기", "S1"));

		expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

		assertThat(llm().calls()).isEqualTo(1);
		assertThat(llm().lastRequest().sentences()).containsExactly("나중에 읽은 책의 1번째 문장입니다.",
				"나중에 읽은 책의 2번째 문장입니다.", "나중에 읽은 책의 3번째 문장입니다.", "나중에 읽은 책의 4번째 문장입니다.");
		assertThat(llm().lastRequest().keptContents()).isEmpty();
	}

	@Test
	@DisplayName("ACT-01 V10 문장 35개 세션 → LLM 입력이 30개(순서대로 앞 30개)")
	void inputIsCappedAtThirty() {
		TestUser user = signUp();
		Completed s = SuggestSetup.completed(user, new WorkerResults(dataSource), "문장이 많은 책",
				SuggestSetup.texts("문장이 많은 책", 35));
		llm().answer(Suggestion.of("목차만 다시 훑기", "S1"));

		expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

		List<String> expected = new ArrayList<>();
		for (int n = 1; n <= 30; n++) {
			expected.add("문장이 많은 책의 " + n + "번째 문장입니다.");
		}
		assertThat(llm().lastRequest().sentences()).containsExactlyElementsOf(expected);
	}

	@Test
	@DisplayName("ACT-01 V11 지운 문장(deleted_at) 하나가 있는 세션 → LLM 입력에 없음")
	void deletedHighlightIsNotSent() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "한 문장을 지운 책");
		rows.deleteHighlight(s.highlightIds().get(1));
		llm().answer(Suggestion.of("첫 문장대로 해 보기", "S1"), Suggestion.of("둘째 번호대로 해 보기", "S2"),
				Suggestion.of("셋째 번호대로 해 보기", "S3"));

		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

		assertThat(llm().lastRequest().sentences()).containsExactly("한 문장을 지운 책의 1번째 문장입니다.",
				"한 문장을 지운 책의 3번째 문장입니다.", "한 문장을 지운 책의 4번째 문장입니다.");
		// 번호는 보낸 문장에 붙는다: S2는 지운 문장이 아니라 그다음 문장
		List<String> hl = s.highlightIds();
		JsonNode suggestions = body.get("suggestions");
		assertThat(SuggestRequests.sourceIds(suggestions.get(0))).containsExactly(hl.get(0));
		assertThat(SuggestRequests.sourceIds(suggestions.get(1))).containsExactly(hl.get(2));
		assertThat(SuggestRequests.sourceIds(suggestions.get(2))).containsExactly(hl.get(3));
	}

	@Test
	@DisplayName("ACT-01 V57 LLM 입력에 문장 글만 있고 사용자 ID·이메일·책 제목이 없다. 제안 받기 중 남은 로그에 문장 글·제안 글이 없다")
	void noPersonalDataSentAndNothingLogged() {
		TestUser user = signUp();
		String email = user.identity().email();
		String title = "새벽 네 시의 독서법";
		List<String> texts = List.of("고요한 새벽에는 생각이 맑아진다고 그는 믿었다.", "작은 습관 하나가 하루의 결을 바꾼다.");
		Completed s = SuggestSetup.completed(user, new WorkerResults(dataSource), title, texts);
		String kept = "새벽 다섯 시에 일어나 물 한 잔 마시기";
		String dropped = "버려질 제안 ".repeat(30) + "끝"; // 211자라 서버가 버린다
		llm().answer(Suggestion.of(kept, "S1", "S2"), Suggestion.of(dropped, "S1"));

		JsonNode body;
		String logs;
		try (LogCapture capture = LogCapture.start()) {
			capture.mark("제안 받기 로그 모으기 시작");
			body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
			logs = capture.text();
		}

		assertThat(SuggestRequests.contents(body)).containsExactly(kept);
		Request request = llm().lastRequest();
		assertThat(request.sentences()).containsExactlyElementsOf(texts);
		assertThat(request.keptContents()).isEmpty();
		for (String text : request.allTexts()) {
			assertThat(text).doesNotContain(user.id()).doesNotContain(email).doesNotContain(title)
				.doesNotContain(s.sessionId());
			for (String hl : s.highlightIds()) {
				assertThat(text).doesNotContain(hl);
			}
		}

		assertThat(logs).contains("제안 받기 로그 모으기 시작");
		assertThat(logs).doesNotContain(texts.get(0)).doesNotContain(texts.get(1)).doesNotContain(kept)
			.doesNotContain(dropped).doesNotContain("버려질 제안");
	}

}
