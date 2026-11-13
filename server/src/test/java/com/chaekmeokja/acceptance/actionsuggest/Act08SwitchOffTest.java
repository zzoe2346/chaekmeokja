package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;
import java.util.UUID;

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
 * 해보기 스위치를 끈 서버(docs/work/2026-11-13-action-cost-guard/spec.md "스위치", ACT-08). 환경변수 대신 같은 설정 키로 끈다
 * (report.md Assumptions). 켠 서버의 대조는 {@link Act08SwitchOnTest}.
 * <p>
 * 가짜 LLM은 늘 답하게 둔다. 서버가 LLM을 부르면 200이 나와 503 판정이 실패한다.
 */
// 스위치를 끄는 테스트 클래스는 모두 이 속성 묶음 그대로 써서 컨텍스트 하나를 함께 쓴다.
// 테스트 DB 연결(상한 100)을 쥐고 있지 않게 쉬는 연결을 남기지 않는다(testing.md Known pitfalls)
@TestPropertySource(properties = { "chaekmeokja.llm.action-suggest-enabled=false",
		"spring.datasource.hikari.maximum-pool-size=2", "spring.datasource.hikari.minimum-idle=0",
		"spring.datasource.hikari.idle-timeout=10000" })
class Act08SwitchOffTest extends ActionLlmTest {

	private static final List<String> STORED = List.of("켜 둔 동안 받은 제안 하나", "켜 둔 동안 받은 제안 둘", "켜 둔 동안 받은 제안 셋");

	@Autowired
	private DataSource dataSource;

	private void llmWouldAnswer() {
		llm().answer(Suggestion.of("부르면 안 되는 제안 하나", "S1"), Suggestion.of("부르면 안 되는 제안 둘", "S2"),
				Suggestion.of("부르면 안 되는 제안 셋", "S3"));
	}

	@Test
	@DisplayName("ACT-08 V1 스위치 꺼짐, 문장 2개를 남기고 되짚어 보기 완료 → 200 next: summary, next 밖의 응답 필드·세션 상태·저장된 문장은 켜짐일 때와 같음")
	void completeGoesToSummary() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		List<String> texts = SuggestSetup.texts("스위치를 끈 날의 책", 2);
		String sessionId = SuggestSetup.reviewing(user, new WorkerResults(dataSource), "스위치를 끈 날의 책", texts)
			.sessionId();

		JsonNode body = SuggestSetup.complete(user, sessionId);

		assertThat(body.get("next").asString()).isEqualTo("summary");
		assertThat(SwitchSetup.fieldNames(body)).containsExactlyInAnyOrder("savedCount", "sentenceCount",
				"highlightIds", "next");
		assertThat(body.get("savedCount").asInt()).isEqualTo(2);
		assertThat(body.get("sentenceCount").asInt()).isEqualTo(2);
		assertThat(body.get("highlightIds")).hasSize(2);
		assertThat(SwitchSetup.sessionStatus(user, sessionId)).isEqualTo("done");
		List<Map<String, Object>> highlights = rows.highlights(sessionId);
		assertThat(highlights).extracting(h -> h.get("review_status")).containsExactly("confirmed", "confirmed");
		assertThat(highlights).extracting(h -> h.get("text")).containsExactlyElementsOf(texts);
		assertThat(highlights).extracting(h -> h.get("public_id"))
			.containsExactly(body.get("highlightIds").get(0).asString(), body.get("highlightIds").get(1).asString());
		assertThat(llm().calls()).isZero();
	}

	@Test
	@DisplayName("ACT-08 V5 스위치 꺼짐, 제안이 없는 완료 세션에 제안 요청 → 503 ACTION_UNAVAILABLE, LLM 호출 0, 상태 none, llm_calls_used 0")
	void suggestIsUnavailable() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "제안을 끈 책");
		llmWouldAnswer();

		expectError(SuggestRequests.suggest(user, s.sessionId()), 503, "ACTION_UNAVAILABLE");

		assertThat(llm().calls()).isZero();
		assertThat(rows.statusOrNone(s.sessionId())).isEqualTo("none");
		assertThat(llmCallsUsed(rows, s.sessionId())).isZero();
		assertThat(rows.items(s.sessionId())).isEmpty();
	}

	@Test
	@DisplayName("ACT-08 V6 스위치 꺼짐, 같은 세션에 제안 요청 5번 → 모두 503, llm_calls_used 0 (상한을 쓰지 않음)")
	void repeatedSuggestDoesNotUseCap() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "다섯 번 두드린 책");
		llmWouldAnswer();

		for (int i = 0; i < 5; i++) {
			expectError(SuggestRequests.suggest(user, s.sessionId()), 503, "ACTION_UNAVAILABLE");
		}

		assertThat(llmCallsUsed(rows, s.sessionId())).isZero();
		assertThat(llm().calls()).isZero();
		assertThat(rows.statusOrNone(s.sessionId())).isEqualTo("none");
		assertThat(rows.items(s.sessionId())).isEmpty();
	}

	@Test
	@DisplayName("ACT-08 V7 스위치 꺼짐, 이미 generated인 세션에 제안 요청 → 200 같은 제안, LLM 호출 0 / 다시 제안 → 503 ACTION_UNAVAILABLE, 제안 행 그대로, regenerations_used 그대로")
	void generatedIsReadOnly() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "켜 둔 동안 제안을 받은 책");
		List<String> ids = generated(s, 0);
		llmWouldAnswer();

		JsonNode body = expectJson(SuggestRequests.suggest(user, s.sessionId()), 200);
		assertThat(body.get("status").asString()).isEqualTo("proposed");
		assertThat(SuggestRequests.suggestionIds(body)).containsExactlyElementsOf(ids);
		assertThat(SuggestRequests.contents(body)).containsExactlyElementsOf(STORED);
		assertThat(llm().calls()).isZero();

		List<ActionRows.Item> before = rows.items(s.sessionId());
		expectError(RegenerateRequests.regenerate(user, s.sessionId(), List.of()), 503, "ACTION_UNAVAILABLE");

		assertThat(rows.items(s.sessionId())).containsExactlyElementsOf(before);
		assertThat(rows.items(s.sessionId(), "proposed")).extracting(ActionRows.Item::publicId)
			.containsExactlyElementsOf(ids);
		assertThat(rows.state(s.sessionId()).regenerationsUsed()).isZero();
		assertThat(rows.state(s.sessionId()).status()).isEqualTo("generated");
		assertThat(llm().calls()).isZero();
	}

	@Test
	@DisplayName("ACT-08 V8 스위치 꺼짐, generated 세션의 제안을 저장(finish) → 201, 해보기 목록에 보임")
	void finishStillSaves() {
		TestUser user = signUp();
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "끈 동안 고른 책");
		List<String> ids = generated(s, 0);

		JsonNode body = expectJson(FinishRequests.finish(user, s.sessionId(), UUID.randomUUID().toString(),
				List.of(FinishRequests.pick(ids.get(0)))), 201);

		assertThat(FinishRequests.actionIds(body)).containsExactly(ids.get(0));
		assertThat(FinishRequests.actionContents(body)).containsExactly(STORED.get(0));
		assertThat(FinishRequests.actionStatuses(body)).containsExactly("todo");
		JsonNode list = expectJson(ActionListRequests.list(user, "status=todo"), 200);
		assertThat(ActionListRequests.itemIds(list)).containsExactly(ids.get(0));
		assertThat(llm().calls()).isZero();
	}

	@Test
	@DisplayName("ACT-08 V8b 스위치 꺼짐, generated 세션 → GET /library 이어서 하기에 해보기 줄이 나옴")
	void libraryShowsPendingAction() {
		TestUser user = signUp();
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "서재에 남은 해보기 책");
		generated(s, 0);

		JsonNode library = LibraryRequests.library(user);

		assertThat(LibraryRequests.pendingSessionIds(library)).containsExactly(s.sessionId());
		assertThat(LibraryRequests.pendingTypes(library)).containsExactly("action");
		assertThat(library.get("pending").get(0).get("suggestionCount").asInt()).isEqualTo(3);
		assertThat(library.get("pendingTotal").asInt()).isEqualTo(1);
	}

	@Test
	@DisplayName("ACT-08 V9 스위치 꺼짐, 남긴 문장 0개로 완료 → next: summary")
	void nothingKeptGoesToSummary() {
		TestUser user = signUp();

		SwitchSetup.Completion done = SwitchSetup.completeWithNothingKept(user, new WorkerResults(dataSource),
				"하나도 남기지 않은 책");

		assertThat(done.body().get("next").asString()).isEqualTo("summary");
		assertThat(done.body().get("savedCount").asInt()).isZero();
	}

	@Test
	@DisplayName("ACT-08 V12 스위치 꺼짐, 검사 순서: 완료 전 → 409 INVALID_STATE / 문장 0개 → 409 NO_HIGHLIGHTS / 남의 세션 → 404 / 다시 제안을 다 쓴 세션 → 409 REGENERATE_LIMIT / 잘못된 keepIds → 422 VALIDATION_FAILED / generating → 409 SUGGESTION_IN_PROGRESS (모두 503 아님) / 대조: 검사를 모두 통과한 세션 → 503")
	void checksComeBeforeSwitch() {
		TestUser user = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		ActionRows rows = new ActionRows(dataSource);
		llmWouldAnswer();

		// 완료 전(reviewing) 세션
		String reviewing = SuggestSetup.reviewing(user, worker, "아직 되짚는 끈 책",
				SuggestSetup.texts("아직 되짚는 끈 책", 2)).sessionId();
		expectError(SuggestRequests.suggest(user, reviewing), 409, "INVALID_STATE");
		expectError(RegenerateRequests.regenerate(user, reviewing, List.of()), 409, "INVALID_STATE");

		// 문장 0개(건너뛰기로 마침)
		String noHighlights = SuggestSetup.completedOnStandardPhoto(user, worker, "건너뛴 끈 책");
		expectError(SuggestRequests.suggest(user, noHighlights), 409, "NO_HIGHLIGHTS");

		// 남의 세션
		TestUser stranger = signUp();
		Completed mine = SuggestSetup.standard(user, worker, "남이 두드린 끈 책");
		expectError(SuggestRequests.suggest(stranger, mine.sessionId()), 404, "NOT_FOUND");
		expectError(RegenerateRequests.regenerate(stranger, mine.sessionId(), List.of()), 404, "NOT_FOUND");

		// 다시 제안을 다 쓴 generated 세션(기본 1회)
		Completed used = SuggestSetup.standard(user, worker, "다시 제안을 쓴 끈 책");
		generated(used, 1);
		expectError(RegenerateRequests.regenerate(user, used.sessionId(), List.of()), 409, "REGENERATE_LIMIT");

		// 잘못된 keepIds: 제안 3개 모두 남김
		Completed keepAll = SuggestSetup.standard(user, worker, "모두 남긴 끈 책");
		List<String> keepAllIds = generated(keepAll, 0);
		expectError(RegenerateRequests.regenerate(user, keepAll.sessionId(), keepAllIds), 422, "VALIDATION_FAILED");

		// generating(방금 시작)
		Completed generating = SuggestSetup.standard(user, worker, "만드는 중인 끈 책");
		rows.insertStuckGenerating(generating.sessionId(), 1, clock().now(), 1);
		expectError(SuggestRequests.suggest(user, generating.sessionId()), 409, "SUGGESTION_IN_PROGRESS");
		expectError(RegenerateRequests.regenerate(user, generating.sessionId(), List.of()), 409,
				"SUGGESTION_IN_PROGRESS");

		assertThat(llm().calls()).isZero();

		// 대조: 검사를 모두 통과하면 503
		expectError(SuggestRequests.suggest(user, mine.sessionId()), 503, "ACTION_UNAVAILABLE");
		expectError(RegenerateRequests.regenerate(user, keepAll.sessionId(), List.of(keepAllIds.get(0))), 503,
				"ACTION_UNAVAILABLE");
		assertThat(llm().calls()).isZero();
		assertThat(rows.statusOrNone(mine.sessionId())).isEqualTo("none");
		assertThat(rows.state(keepAll.sessionId()).regenerationsUsed()).isZero();
	}

	/** 스위치를 켠 동안 제안 세 개({@link #STORED})를 받아 둔 상태로 만든다(API로는 못 만든다, {@link SwitchRows}) */
	private List<String> generated(Completed s, int regenerationsUsed) {
		return new SwitchRows(dataSource).insertGenerated(s.sessionId(), s.highlightIds().subList(0, 3), STORED,
				regenerationsUsed, 1 + regenerationsUsed, clock().now());
	}

	private static int llmCallsUsed(ActionRows rows, String sessionId) {
		ActionRows.State state = rows.state(sessionId);
		return state == null ? 0 : state.llmCallsUsed();
	}

}
