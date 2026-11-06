package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.FinishRequests.pick;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.FinishRequests.Suggested;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 저장과 다시 제안이 같은 세션에서 겹칠 때(docs/work/2026-11-05-action-suggest/spec.md "Decisions"의 "finish와 다시 제안").
 * finish는 상태 행을 잠그고 {@code generating}이면 409, 다시 제안의 저장은 자기 시도의 {@code generating}일 때만 한다.
 * 그래서 끝난 뒤 {@code finished}인데 {@code proposed} 행이 남는 일은 없어야 한다.
 * <p>
 * 두 요청 모두 같은 상태 행을 거친다. 다시 제안은 LLM이 잠깐 기다렸다 답해(제한 시간보다 짧게) finish가 그 사이에 들어올 수 있게 한다.
 * 다시 제안은 첫 제안 하나를 남기고, finish는 그것을 고른다. 다시 제안이 먼저 끝나도 고른 것은 여전히 {@code proposed}다.
 */
class Act02FinishConcurrencyTest extends ActionLlmTest {

	private static final int ROUNDS = 10;

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-02 V33 finish와 다시 제안을 동시에 × 10회 → (finish 201, 다시 제안 409 INVALID_STATE) 또는 (다시 제안 200 뒤 finish 201, 또는 finish 409 SUGGESTION_IN_PROGRESS) 중 하나. 끝나면 finished인데 proposed 행이 남은 경우는 없다")
	void finishAndRegenerateDoNotLeaveProposed() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);

		for (int round = 0; round < ROUNDS; round++) {
			Suggested sg = FinishRequests.suggested(user, dataSource, llm(), "저장과 다시 제안이 겹치는 책 " + round);
			String kept = sg.ids().get(0);
			llm().answerAfter(Duration.ofMillis(500), Suggestion.of("겹친 뒤 새 제안 하나", "S2"),
					Suggestion.of("겹친 뒤 새 제안 둘", "S4"));
			String key = UUID.randomUUID().toString();

			List<ApiResponse> responses = Concurrently.run(2,
					i -> i == 0 ? ApiResponse.of(FinishRequests.finish(user, sg.sessionId(), key, List.of(pick(kept))))
							: ApiResponse.of(RegenerateRequests.regenerate(user, sg.sessionId(), List.of(kept))));
			ApiResponse finish = responses.get(0);
			ApiResponse regenerate = responses.get(1);

			String at = "회차 " + round + " finish " + finish.status() + " " + finish.body().path("code").asString()
					+ ", 다시 제안 " + regenerate.status() + " " + regenerate.body().path("code").asString();
			boolean finishFirst = finish.status() == 201 && regenerate.status() == 409
					&& "INVALID_STATE".equals(regenerate.body().path("code").asString());
			boolean regenerateThenFinish = regenerate.status() == 200 && finish.status() == 201;
			boolean finishBlocked = regenerate.status() == 200 && finish.status() == 409
					&& "SUGGESTION_IN_PROGRESS".equals(finish.body().path("code").asString());
			assertThat(finishFirst || regenerateThenFinish || finishBlocked).as(at + " 허용된 조합").isTrue();

			String status = rows.state(sg.sessionId()).status();
			if (status.equals("finished")) {
				assertThat(rows.items(sg.sessionId(), "proposed")).as(at + " finished인데 proposed").isEmpty();
			}
			if (finish.status() == 201) {
				assertThat(status).as(at + " 상태").isEqualTo("finished");
				assertThat(rows.items(sg.sessionId(), "todo")).as(at + " todo").extracting(ActionRows.Item::publicId)
					.containsExactly(kept);
			}
			else {
				assertThat(status).as(at + " 상태").isEqualTo("generated");
				assertThat(rows.items(sg.sessionId(), "proposed")).as(at + " proposed").hasSizeLessThanOrEqualTo(3)
					.extracting(ActionRows.Item::publicId).contains(kept);
			}
			if (finishFirst) {
				assertThat(rows.state(sg.sessionId()).regenerationsUsed()).as(at + " regenerations_used").isZero();
			}
		}
	}

}
