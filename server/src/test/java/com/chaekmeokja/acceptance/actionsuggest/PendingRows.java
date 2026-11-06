package com.chaekmeokja.acceptance.actionsuggest;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;

import javax.sql.DataSource;

import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 서재 {@code pending}과 책 지우기에서 API에 나오지 않는 행을 DB에서 본다(docs/work/2026-11-05-action-suggest/spec.md "데이터").
 * <ul>
 * <li>{@code action_suggestion_states.generated_at}은 응답에 없다(V50: 다시 제안해도 그대로인지).</li>
 * <li>책을 지우면 세션 행도 사라져 공개 ID로는 남은 행을 찾을 수 없다. 그래서 지우기 전에 내부 ID를 잡아 두고, 그 ID로 남은 행을 센다(V53).</li>
 * </ul>
 */
final class PendingRows {

	private final JdbcTemplate jdbc;

	PendingRows(DataSource dataSource) {
		this.jdbc = new JdbcTemplate(dataSource);
	}

	/** 이 세션(se_…)의 {@code action_suggestion_states.generated_at}. 행이 없거나 비면 null */
	Instant generatedAt(String sessionPublicId) {
		List<Timestamp> rows = jdbc.query("""
				SELECT st.generated_at
				FROM action_suggestion_states st JOIN reading_sessions s ON s.id = st.session_id
				WHERE s.public_id = ?
				""", (rs, i) -> rs.getTimestamp(1), sessionPublicId);
		return rows.isEmpty() || rows.get(0) == null ? null : rows.get(0).toInstant();
	}

	/** 이 세션(se_…)의 내부 ID */
	long sessionId(String sessionPublicId) {
		return jdbc.queryForObject("SELECT id FROM reading_sessions WHERE public_id = ?", Long.class,
				sessionPublicId);
	}

	/** 이 세션(내부 ID)의 {@code action_items} 내부 ID, {@code id} 순 */
	List<Long> itemIds(long sessionId) {
		return jdbc.queryForList("SELECT id FROM action_items WHERE session_id = ? ORDER BY id", Long.class,
				sessionId);
	}

	/** 이 세션(내부 ID)의 {@code action_items} 행 수 */
	int items(long sessionId) {
		return jdbc.queryForObject("SELECT count(*) FROM action_items WHERE session_id = ?", Integer.class,
				sessionId);
	}

	/** 이 세션(내부 ID)의 {@code action_suggestion_states} 행 수 */
	int states(long sessionId) {
		return jdbc.queryForObject("SELECT count(*) FROM action_suggestion_states WHERE session_id = ?",
				Integer.class, sessionId);
	}

	/** 이 해보기들(내부 ID)의 {@code action_sources} 행 수 */
	int sources(List<Long> itemIds) {
		int total = 0;
		for (long itemId : itemIds) {
			total += jdbc.queryForObject("SELECT count(*) FROM action_sources WHERE action_id = ?", Integer.class,
					itemId);
		}
		return total;
	}

}
