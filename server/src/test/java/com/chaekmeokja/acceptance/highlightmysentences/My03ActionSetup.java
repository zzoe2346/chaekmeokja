package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.FakeActionSuggester;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.TestUser;

import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.JsonNode;

/**
 * 문장 상세의 {@code actions}를 보려고 해보기를 만든다(docs/work/2026-11-05-action-suggest/spec.md "POST …/action-suggestions",
 * "POST …/finish", "PATCH /actions/{actionId}", "DELETE /actions/{actionId}"). {@code actionsuggest} 패키지의 같은 도우미는
 * package-private이라 따로 둔다.
 * <p>
 * 저장한 해보기({@code todo}·{@code done}·지운 것)는 API로 만든다. 아래 둘만 SQL로 쓴다.
 * <ul>
 * <li>{@code proposed}·{@code dismissed} 행: 한 문장은 한 세션에만 있고 세션의 제안은 3자리다. 셋을 모두 저장해야 todo·done·지운 것이 되고,
 * finish를 마치면 세션의 {@code proposed}는 남지 않는다. 그래서 같은 문장이 출처인 {@code proposed}·{@code dismissed}를 API로 함께 둘 수 없다</li>
 * <li>{@code saved_at}: finish 한 번이 고른 것 모두에 같은 시각을 쓴다. 상세의 순서({@code saved_at} 내림차순)를 보려면 시각이 달라야 한다</li>
 * </ul>
 */
final class My03ActionSetup {

	private final JdbcTemplate jdbc;

	My03ActionSetup(DataSource dataSource) {
		this.jdbc = new JdbcTemplate(dataSource);
	}

	/**
	 * 마친 세션에서 LLM이 이 문구들을 주게 해 제안을 받고(근거는 모두 {@code S1}), 모두 골라 finish한다. 저장한 해보기 ID를 문구 순서대로
	 * 돌려준다. {@code S1}이 {@code sourceHighlightId}인지 확인한다.
	 */
	List<String> saveAllFromFirstSentence(TestUser user, FakeActionSuggester llm, String sessionId,
			String sourceHighlightId, List<String> contents) {
		Suggestion[] answer = contents.stream().map(c -> Suggestion.of(c, "S1")).toArray(Suggestion[]::new);
		llm.answer(answer);
		JsonNode suggested = expectJson(
				NoRetryApi.of(user).post().uri("/sessions/{sessionId}/action-suggestions", sessionId).exchange(), 200);
		List<String> ids = new ArrayList<>();
		List<String> got = new ArrayList<>();
		for (JsonNode s : suggested.get("suggestions")) {
			ids.add(s.get("suggestionId").asString());
			got.add(s.get("content").asString());
			for (JsonNode source : s.get("sources")) {
				if (!sourceHighlightId.equals(source.get("highlightId").asString())) {
					throw new IllegalStateException("준비: 제안의 출처가 정한 문장이 아니다");
				}
			}
		}
		if (!got.equals(contents)) {
			throw new IllegalStateException("준비: 제안이 정한 문구가 아니다 " + got);
		}

		List<Map<String, Object>> accept = new ArrayList<>();
		for (String id : ids) {
			Map<String, Object> pick = new LinkedHashMap<>();
			pick.put("suggestionId", id);
			accept.add(pick);
		}
		JsonNode finished = expectJson(NoRetryApi.of(user).post()
			.uri("/sessions/{sessionId}/action-suggestions/finish", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("accept", accept)).exchange(), 201);
		List<String> saved = new ArrayList<>();
		finished.get("actions").forEach(a -> saved.add(a.get("id").asString()));
		if (!saved.equals(ids)) {
			throw new IllegalStateException("준비: 저장한 해보기가 고른 것과 다르다 " + saved);
		}
		return saved;
	}

	/** {@code PATCH /actions/{actionId}} {@code {"status": "done"}} */
	void markDone(TestUser user, String actionId) {
		expectJson(user.api().patch().uri("/actions/{actionId}", actionId).contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("status", "done")).exchange(), 200);
	}

	/** {@code DELETE /actions/{actionId}} */
	void delete(TestUser user, String actionId) {
		user.api().delete().uri("/actions/{actionId}", actionId).exchange().expectStatus().isEqualTo(204);
	}

	/** 이 해보기(ac_…)의 {@code saved_at}을 쓴다(위 주석: finish 한 번은 같은 시각을 쓴다) */
	void setSavedAt(String actionId, Instant at) {
		if (jdbc.update("UPDATE action_items SET saved_at = ? WHERE public_id = ?", Timestamp.from(at), actionId) != 1) {
			throw new IllegalStateException("준비: 해보기 행이 없다");
		}
	}

	/**
	 * 이 세션(se_…)에 이 상태({@code proposed}·{@code dismissed})의 제안 행을 넣고, 출처를 이 문장(hl_…) 하나로 둔다(위 주석: API로 만들 수
	 * 없다). {@code saved_at}은 비운다. 넣은 행의 ID(ac_…)를 돌려준다.
	 */
	String insertUnsaved(String sessionId, String highlightId, int slot, String status, String content, Instant at) {
		String publicId = "ac_" + UUID.randomUUID().toString().replace("-", "");
		Timestamp now = Timestamp.from(at);
		int inserted = jdbc.update("""
				INSERT INTO action_items
				    (public_id, user_id, session_id, book_id, slot, status, content, original_content, created_at, updated_at)
				SELECT ?, s.user_id, s.id, s.book_id, ?, ?, ?, ?, ?, ?
				FROM reading_sessions s WHERE s.public_id = ?
				""", publicId, slot, status, content, content, now, now, sessionId);
		if (inserted != 1) {
			throw new IllegalStateException("준비: 세션 행이 없다");
		}
		jdbc.update("""
				INSERT INTO action_sources (action_id, highlight_id, position)
				SELECT a.id, h.id, 1 FROM action_items a, highlights h WHERE a.public_id = ? AND h.public_id = ?
				""", publicId, highlightId);
		return publicId;
	}

}
