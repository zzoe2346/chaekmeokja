package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * 되짚어 보기를 마친 세션의 제안 받기(docs/work/2026-11-05-action-suggest/spec.md "POST /sessions/{sessionId}/action-suggestions",
 * "제안 상태"). 응답은 HTTP로, {@code slot}·상태·{@code llm_calls_used}는 {@link ActionRows}로 본다.
 */
// 이 테스트는 상한에 닿았을 때의 동작을 본다. 정책 값은 고정해 둔다(운영 값은 docs/work/2026-11-13-action-cost-guard).
// 네 클래스가 같은 값이라 컨텍스트 하나를 함께 쓴다. 테스트 DB 연결(상한 100)을 쥐고 있지 않게 쉬는 연결을 남기지 않는다(testing.md Known pitfalls)
@TestPropertySource(properties = { "chaekmeokja.policies.max-regenerations=3",
		"chaekmeokja.policies.action-llm-calls-max=6", "spring.datasource.hikari.maximum-pool-size=2",
		"spring.datasource.hikari.minimum-idle=0", "spring.datasource.hikari.idle-timeout=10000" })
class Act01SuggestTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-01 V1 표준 세션, LLM이 제안 3개(S1·S2, S3, S4) → 200, proposed 3행 slot 1·2·3, 각 sources가 hl1·hl2 / hl3 / hl4, regenerationsLeft 3, 상태 generated, llm_calls_used 1")
	void threeSuggestionsWithSources() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "아침 산책의 기술");
		llm().answer(Suggestion.of("내일 아침 10분 걷기", "S1", "S2"), Suggestion.of("걷고 나서 한 줄 적기", "S3"),
				Suggestion.of("주말에 새 길로 걷기", "S4"));

		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

		assertThat(body.get("status").asString()).isEqualTo("proposed");
		assertThat(body.get("regenerationsLeft").asInt()).isEqualTo(3);
		assertThat(SuggestRequests.contents(body)).containsExactly("내일 아침 10분 걷기", "걷고 나서 한 줄 적기", "주말에 새 길로 걷기");
		List<String> hl = s.highlightIds();
		JsonNode suggestions = body.get("suggestions");
		assertThat(SuggestRequests.sourceIds(suggestions.get(0))).containsExactly(hl.get(0), hl.get(1));
		assertThat(SuggestRequests.sourceIds(suggestions.get(1))).containsExactly(hl.get(2));
		assertThat(SuggestRequests.sourceIds(suggestions.get(2))).containsExactly(hl.get(3));
		JsonNode firstSource = suggestions.get(0).get("sources").get(0);
		assertThat(firstSource.get("text").asString()).isEqualTo(s.texts().get(0));
		assertThat(firstSource.get("bookTitle").asString()).isEqualTo("아침 산책의 기술");
		assertThat(firstSource.get("page").asInt()).isEqualTo(SuggestSetup.PAGE);
		assertThat(suggestions.get(1).get("sources").get(0).get("text").asString()).isEqualTo(s.texts().get(2));

		List<ActionRows.Item> items = rows.items(s.sessionId());
		assertThat(items).extracting(ActionRows.Item::status).containsExactly("proposed", "proposed", "proposed");
		assertThat(items).extracting(ActionRows.Item::slot).containsExactly(1, 2, 3);
		assertThat(items).extracting(ActionRows.Item::publicId)
			.containsExactlyElementsOf(SuggestRequests.suggestionIds(body));
		assertThat(rows.state(s.sessionId()).status()).isEqualTo("generated");
		assertThat(rows.state(s.sessionId()).llmCallsUsed()).isEqualTo(1);
		assertThat(llm().calls()).isEqualTo(1);
		assertThat(llm().lastRequest().count()).isEqualTo(3);
	}

	@Test
	@DisplayName("ACT-01 P-ACT-03 V2 LLM이 2개만 → 200, 제안 2개(채우지 않음)")
	void fewerSuggestionsAreNotFilled() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "두 가지만 남는 책");
		llm().answer(Suggestion.of("하루 한 번 감사 메모", "S1"), Suggestion.of("잠들기 전 휴대폰 멀리 두기", "S2"));

		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

		assertThat(SuggestRequests.contents(body)).containsExactly("하루 한 번 감사 메모", "잠들기 전 휴대폰 멀리 두기");
		assertThat(rows.items(s.sessionId(), "proposed")).hasSize(2);
		assertThat(llm().calls()).isEqualTo(1);
	}

	@Test
	@DisplayName("ACT-07 V3 같은 요청을 다시 → 200, 같은 suggestionId·content, LLM 호출 수 그대로")
	void againReturnsSameSuggestions() {
		TestUser user = signUp();
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "다시 펼친 책");
		llm().answer(Suggestion.of("점심 뒤 5분 스트레칭", "S1"), Suggestion.of("물 한 컵 더 마시기", "S2"),
				Suggestion.of("퇴근길 한 정거장 걷기", "S3"));
		JsonNode first = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		int callsAfterFirst = llm().calls();
		// 다시 부르면 답이 달라지게 해 둔다. 같은 제안이 오면 저장된 것을 준 것이다
		llm().answer(Suggestion.of("전혀 다른 제안", "S4"));

		JsonNode again = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);

		assertThat(SuggestRequests.suggestionIds(again)).containsExactlyElementsOf(SuggestRequests.suggestionIds(first));
		assertThat(SuggestRequests.contents(again)).containsExactly("점심 뒤 5분 스트레칭", "물 한 컵 더 마시기", "퇴근길 한 정거장 걷기");
		assertThat(again.get("status").asString()).isEqualTo("proposed");
		assertThat(again.get("regenerationsLeft").asInt()).isEqualTo(3);
		assertThat(callsAfterFirst).isEqualTo(1);
		assertThat(llm().calls()).isEqualTo(1);
	}

	@Test
	@DisplayName("ACT-01 V4 confirmed 0개, dismissed만 있는 마친 세션 → 409 NO_HIGHLIGHTS, LLM 안 부름 / 1개 → 200")
	void noConfirmedHighlights() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);
		llm().answer(Suggestion.of("한 문장으로 하루 정리하기", "S1"));

		String onlyDismissed = SuggestSetup.completedOnStandardPhoto(user, worker, "건너뛴 책");
		assertThat(rows.highlights(onlyDismissed)).isNotEmpty()
			.allSatisfy(h -> assertThat(h.get("review_status")).isEqualTo("dismissed"));

		expectError(SuggestRequests.suggest(user, onlyDismissed), 409, "NO_HIGHLIGHTS");
		assertThat(llm().calls()).isZero();
		assertThat(rows.items(onlyDismissed)).isEmpty();

		// 대조: confirmed 문장이 1개면 제안을 받는다
		String oneConfirmed = SuggestSetup.completedOnStandardPhoto(user, worker, "한 문장만 고른 책", 0);
		JsonNode body = expectJson(SuggestRequests.suggest(user, oneConfirmed), 200);
		assertThat(SuggestRequests.contents(body)).containsExactly("한 문장으로 하루 정리하기");
		assertThat(llm().calls()).isEqualTo(1);
		assertThat(llm().lastRequest().sentences()).hasSize(1);
	}

	@Test
	@DisplayName("ACT-01 V5 reviewing·열린 세션 → 409 INVALID_STATE, LLM 안 부름")
	void sessionMustBeReviewed() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		llm().answer(Suggestion.of("오늘 읽은 쪽 다시 보기", "S1"));
		List<String> texts = SuggestSetup.texts("아직 되짚는 책", 2);
		String reviewing = SuggestSetup.reviewing(user, new WorkerResults(dataSource), "아직 되짚는 책", texts)
			.sessionId();
		String open = SuggestSetup.startSession(user, "아직 읽는 책");

		expectError(SuggestRequests.suggest(user, reviewing), 409, "INVALID_STATE");
		expectError(SuggestRequests.suggest(user, open), 409, "INVALID_STATE");
		assertThat(llm().calls()).isZero();
		assertThat(rows.items(reviewing)).isEmpty();
		assertThat(rows.items(open)).isEmpty();

		// 대조: 같은 세션을 마치면 제안을 받는다
		SuggestSetup.complete(user, reviewing);
		JsonNode body = expectJson(SuggestRequests.suggest(user, reviewing), 200);
		assertThat(SuggestRequests.contents(body)).containsExactly("오늘 읽은 쪽 다시 보기");
		assertThat(llm().calls()).isEqualTo(1);
	}

}
