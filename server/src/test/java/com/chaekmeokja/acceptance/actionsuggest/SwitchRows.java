package com.chaekmeokja.acceptance.actionsuggest;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import javax.sql.DataSource;

import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 해보기 스위치를 끈 테스트의 준비(docs/work/2026-11-13-action-cost-guard/spec.md "스위치"). 스위치를 끈 서버는 제안을 만들지 않으므로,
 * "스위치를 켠 동안 제안을 받아 둔 세션"({@code generated})은 API로 만들 수 없다. 켜고 끄기는 서버 재시작으로만 반영된다. 그래서 그
 * 세션의 상태 행과 제안 행({@code proposed}, 근거 문장 포함)을 DB에 직접 넣는다. 모양은 제안 받기가 남기는 것과 같다
 * (docs/work/2026-11-05-action-suggest/spec.md "데이터").
 */
final class SwitchRows {

	private final JdbcTemplate jdbc;

	SwitchRows(DataSource dataSource) {
		this.jdbc = new JdbcTemplate(dataSource);
	}

	/**
	 * 이 세션(se_…, 되짚어 보기를 마침, 상태 행 없음)을 {@code generated}로 만들고, {@code contents}를 {@code slot} 1부터 {@code proposed}
	 * 제안으로 넣는다. {@code i}번째 제안의 근거는 {@code highlightIds.get(i)} 한 개다. 넣은 제안 ID(ac_…)를 {@code slot} 순으로 돌려준다.
	 */
	List<String> insertGenerated(String sessionPublicId, List<String> highlightIds, List<String> contents,
			int regenerationsUsed, int llmCallsUsed, Instant at) {
		Timestamp now = Timestamp.from(at);
		int inserted = jdbc.update("""
				INSERT INTO action_suggestion_states
				    (session_id, user_id, status, attempt, generating_started_at, generated_at, regenerations_used,
				     llm_calls_used, created_at, updated_at)
				SELECT s.id, s.user_id, 'generated', ?, ?, ?, ?, ?, ?, ?
				FROM reading_sessions s WHERE s.public_id = ?
				""", llmCallsUsed, now, now, regenerationsUsed, llmCallsUsed, now, now, sessionPublicId);
		if (inserted != 1) {
			throw new IllegalStateException("세션 행이 없다: " + sessionPublicId);
		}
		List<String> ids = new ArrayList<>();
		for (int i = 0; i < contents.size(); i++) {
			String publicId = "ac_" + UUID.randomUUID().toString().replace("-", "");
			jdbc.update("""
					INSERT INTO action_items
					    (public_id, user_id, session_id, book_id, slot, status, content, original_content, created_at,
					     updated_at)
					SELECT ?, s.user_id, s.id, s.book_id, ?, 'proposed', ?, ?, ?, ?
					FROM reading_sessions s WHERE s.public_id = ?
					""", publicId, i + 1, contents.get(i), contents.get(i), now, now, sessionPublicId);
			int source = jdbc.update("""
					INSERT INTO action_sources (action_id, highlight_id, position)
					SELECT a.id, h.id, 0 FROM action_items a, highlights h
					WHERE a.public_id = ? AND h.public_id = ?
					""", publicId, highlightIds.get(i));
			if (source != 1) {
				throw new IllegalStateException("근거 문장 행이 없다: " + highlightIds.get(i));
			}
			ids.add(publicId);
		}
		return ids;
	}

}
