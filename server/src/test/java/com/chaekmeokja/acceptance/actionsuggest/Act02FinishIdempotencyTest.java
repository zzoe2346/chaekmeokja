package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.FinishRequests.pick;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.FinishRequests.Suggested;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 같은 {@code Idempotency-Key}로 저장을 다시 보낼 때(docs/work/2026-11-05-action-suggest/spec.md
 * "POST /sessions/{sessionId}/action-suggestions/finish"의 "장부", ADR 0010).
 * <p>
 * 마친 세션에는 키와 상관없이 저장된 해보기로 같은 응답을 다시 만들어 준다(V30). 그래서 "같은 키로 다시 → 201 같은 본문"만으로는 장부가
 * 없어도 통과한다. 장부가 있어야만 맞는 것(같은 키·다른 본문의 422 {@code IDEMPOTENCY_KEY_REUSED}, 동시의 409
 * {@code IDEMPOTENCY_IN_PROGRESS})을 함께 본다.
 */
class Act02FinishIdempotencyTest extends ActionLlmTest {

	private static final int ROUNDS = 10;

	private static final int THREADS = 5;

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-02 ADR 0010 V29 같은 키·같은 본문으로 다시 → 201 같은 본문, 행 그대로 / 같은 키, 다른 accept → 422 IDEMPOTENCY_KEY_REUSED")
	void sameKeyReplaysAndDifferentBodyIsRejected() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = FinishRequests.suggested(user, dataSource, llm(), "같은 키로 두 번 저장할 책");
		String sessionId = sg.sessionId();
		String key = UUID.randomUUID().toString();
		List<Map<String, Object>> accept = List.of(pick(sg.ids().get(0), "고쳐서 저장한 문구"), pick(sg.ids().get(2)));
		Instant savedAt = clock().now();

		JsonNode first = expectJson(FinishRequests.finish(user, sessionId, key, accept), 201);
		List<ActionRows.Item> after = rows.items(sessionId);
		assertThat(rows.items(sessionId, "todo")).hasSize(2);

		clock().advance(Duration.ofMinutes(1));
		JsonNode again = expectJson(FinishRequests.finish(user, sessionId, key, accept), 201);

		assertThat(again).isEqualTo(first);
		assertThat(rows.items(sessionId)).isEqualTo(after);
		assertThat(rows.savedAt(sg.ids().get(0))).isEqualTo(savedAt);
		assertThat(rows.savedAt(sg.ids().get(2))).isEqualTo(savedAt);

		expectError(FinishRequests.finish(user, sessionId, key, List.of(pick(sg.ids().get(1)))), 422,
				"IDEMPOTENCY_KEY_REUSED");
		assertThat(rows.items(sessionId)).isEqualTo(after);
		assertThat(rows.state(sessionId).status()).isEqualTo("finished");
	}

	@Test
	@DisplayName("ACT-02 ADR 0010 V30 마친 뒤 새 키로 → 201, 저장된 해보기로 같은 actions")
	void newKeyAfterFinishRebuildsFromSaved() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);
		Suggested sg = FinishRequests.suggested(user, dataSource, llm(), "마친 뒤 새 키로 다시 저장할 책");
		String sessionId = sg.sessionId();
		List<Map<String, Object>> accept = List.of(pick(sg.ids().get(1), "고쳐서 저장한 문구"), pick(sg.ids().get(0)));

		JsonNode first = expectJson(FinishRequests.finish(user, sessionId, UUID.randomUUID().toString(), accept), 201);
		assertThat(FinishRequests.actionIds(first)).containsExactly(sg.ids().get(0), sg.ids().get(1));
		assertThat(FinishRequests.actionContents(first)).containsExactly("저장할 제안 하나", "고쳐서 저장한 문구");
		List<ActionRows.Item> after = rows.items(sessionId);

		JsonNode sameBody = expectJson(FinishRequests.finish(user, sessionId, UUID.randomUUID().toString(), accept),
				201);
		assertThat(sameBody).isEqualTo(first);
		assertThat(rows.items(sessionId)).isEqualTo(after);

		// 본문이 달라도 저장된 해보기로 답한다(spec "처리 트랜잭션" 2: finished면 accept를 보기 전에 다시 만든다)
		JsonNode otherBody = expectJson(
				FinishRequests.finish(user, sessionId, UUID.randomUUID().toString(), List.of()), 201);
		assertThat(otherBody).isEqualTo(first);
		assertThat(rows.items(sessionId)).isEqualTo(after);
		assertThat(rows.items(sessionId, "todo")).extracting(ActionRows.Item::publicId)
			.containsExactly(sg.ids().get(0), sg.ids().get(1));
		assertThat(rows.state(sessionId).status()).isEqualTo("finished");
	}

	@Test
	@DisplayName("ACT-02 V31 같은 키로 동시에 다섯 번 × 10회 → 201 또는 409 IDEMPOTENCY_IN_PROGRESS, 201들은 같은 본문, todo 행은 한 번 몫")
	void concurrentFinishWithSameKey() {
		TestUser user = signUp();
		ActionRows rows = new ActionRows(dataSource);

		for (int round = 0; round < ROUNDS; round++) {
			Suggested sg = FinishRequests.suggested(user, dataSource, llm(), "같은 키로 겹쳐 저장할 책 " + round);
			String key = UUID.randomUUID().toString();
			List<Map<String, Object>> accept = List.of(pick(sg.ids().get(0)), pick(sg.ids().get(1), "겹쳐 고친 문구"));

			List<ApiResponse> responses = Concurrently.run(THREADS,
					i -> ApiResponse.of(FinishRequests.finish(user, sg.sessionId(), key, accept)));

			String at = "회차 " + round;
			for (ApiResponse r : responses) {
				if (r.status() != 201) {
					assertThat(r.status()).as(at + " 201이 아닌 응답의 상태").isEqualTo(409);
					assertThat(r.body().path("code").asString()).as(at + " 409의 code")
						.isEqualTo("IDEMPOTENCY_IN_PROGRESS");
				}
			}
			List<JsonNode> created = responses.stream().filter(r -> r.status() == 201).map(ApiResponse::body)
				.toList();
			assertThat(created).as(at + " 201 응답").isNotEmpty();
			assertThat(created.stream().distinct().toList()).as(at + " 201 본문").hasSize(1);
			assertThat(FinishRequests.actionIds(created.get(0))).as(at + " actions")
				.containsExactly(sg.ids().get(0), sg.ids().get(1));
			assertThat(rows.items(sg.sessionId(), "todo")).as(at + " todo 행").extracting(ActionRows.Item::publicId)
				.containsExactly(sg.ids().get(0), sg.ids().get(1));
			assertThat(rows.items(sg.sessionId())).as(at + " 모든 행").hasSize(3);
			assertThat(rows.state(sg.sessionId()).status()).as(at + " 상태").isEqualTo("finished");
		}
	}

}
