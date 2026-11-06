package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.SummaryRequests.actionContents;
import static com.chaekmeokja.acceptance.actionsuggest.SummaryRequests.actionIds;
import static com.chaekmeokja.acceptance.actionsuggest.SummaryRequests.summary;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SummaryRequests.PhotoSession;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 완료 요약(docs/work/2026-11-05-action-suggest/spec.md "GET /sessions/{sessionId}/summary", ACT-05).
 */
class Act05SummaryTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-05 V36 사진 4장, 문장 3개, 해보기 2개 저장, 1개는 지움 → photoCount: 4, savedCount: 3, actions 1개, readSeconds는 세션 값 / 남은 하나를 done으로 바꾼 뒤 → actions에 그대로 있고 savedCount: 3 그대로")
	void summaryOfReviewedSession() {
		TestUser me = signUp();
		WorkerResults worker = new WorkerResults(dataSource);
		String title = "요약을 보는 책";

		// 사진 4장, 40분 읽고 끝냄. 사진 1에서 2문장, 사진 2에서 1문장을 고르고 사진 3·4는 고르지 않는다
		PhotoSession s = SummaryRequests.openWithPhotos(me, title, 4);
		clock().advance(Duration.ofMinutes(40));
		SummaryRequests.end(me, s.sessionId());
		List<String> photo1 = List.of("요약 책의 첫 문장입니다.", "요약 책의 둘째 문장입니다.");
		List<String> photo2 = List.of("요약 책의 셋째 문장입니다.");
		SummaryRequests.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(0), photo1, 0, 1);
		SummaryRequests.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(1), photo2, 0);
		SummaryRequests.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(2), List.of("고르지 않은 문장입니다."));
		SummaryRequests.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(3), List.of("역시 고르지 않은 문장."));
		JsonNode completed = SuggestSetup.complete(me, s.sessionId());
		assertThat(completed.get("highlightIds")).hasSize(3);

		// 제안 3개를 받아 앞의 2개를 저장하고, 첫째를 지운다
		llm().answer(Suggestion.of("요약 해보기 하나", "S1"), Suggestion.of("요약 해보기 둘", "S2"),
				Suggestion.of("요약 해보기 셋", "S3"));
		JsonNode suggested = expectJson(SuggestRequests.suggest(me, s.sessionId()), 200);
		List<String> ids = SuggestRequests.suggestionIds(suggested);
		assertThat(ids).hasSize(3);
		expectJson(FinishRequests.finish(me, s.sessionId(), UUID.randomUUID().toString(),
				List.of(FinishRequests.pick(ids.get(0)), FinishRequests.pick(ids.get(1)))), 201);
		DeleteRequests.delete(me, ids.get(0)).expectStatus().isEqualTo(204);

		int sessionReadSeconds = expectJson(SummaryRequests.session(me, s.sessionId()), 200).get("readSeconds")
			.asInt();
		assertThat(sessionReadSeconds).isEqualTo(2400);

		JsonNode body = expectJson(summary(me, s.sessionId()), 200);
		assertThat(body.get("photoCount").asInt()).isEqualTo(4);
		assertThat(body.get("savedCount").asInt()).isEqualTo(3);
		assertThat(body.get("readSeconds").asInt()).isEqualTo(sessionReadSeconds);
		assertThat(actionIds(body)).containsExactly(ids.get(1));
		assertThat(actionContents(body)).containsExactly("요약 해보기 둘");

		// 남은 하나를 done으로 → actions에 그대로, savedCount 그대로
		expectJson(ActionListRequests.patch(me, ids.get(1), Map.of("status", "done")), 200);
		JsonNode afterDone = expectJson(summary(me, s.sessionId()), 200);
		assertThat(actionIds(afterDone)).containsExactly(ids.get(1));
		assertThat(actionContents(afterDone)).containsExactly("요약 해보기 둘");
		assertThat(afterDone.get("savedCount").asInt()).isEqualTo(3);
		assertThat(afterDone.get("photoCount").asInt()).isEqualTo(4);
	}

	@Test
	@DisplayName("ACT-05 V39 열린 세션 → 409 INVALID_STATE / 사진 없이 끝난 세션 → 200")
	void openSessionIsRejectedAndPhotolessEndedIsAnswered() {
		TestUser me = signUp();
		// 사용자당 열린 세션은 하나라, 사진 없이 끝낸 세션을 먼저 만든 뒤 열린 세션을 시작한다
		String photoless = SummaryRequests.endedWithoutPhotos(me, "사진 없이 읽은 책");

		String open = SuggestSetup.startSession(me, "아직 읽는 책");
		expectError(summary(me, open), 409, "INVALID_STATE");

		JsonNode body = expectJson(summary(me, photoless), 200);
		assertThat(body.get("photoCount").asInt()).isEqualTo(0);
		assertThat(body.get("savedCount").asInt()).isEqualTo(0);
		assertThat(body.get("actions")).isEmpty();
		assertThat(body.get("askNotification").asBoolean()).isFalse();
	}

}
