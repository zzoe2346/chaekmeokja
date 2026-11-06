package com.chaekmeokja.acceptance.actionsuggest;

import java.sql.Timestamp;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.TestClock;

import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 제안 상태와 제안 행을 DB에서 직접 본다(docs/work/2026-11-05-action-suggest/spec.md "데이터"). 상태({@code status}·
 * {@code llm_calls_used})와 {@code slot}은 API에 나오지 않고, 제안이 실패했을 때 행이 남지 않았는지도 API로는 볼 수 없기 때문이다.
 * <p>
 * 쓰는 것도 둘 있다. 문장 지우기 API(MY-05)가 아직 없어 {@link #deleteHighlight}로 {@code deleted_at}을 쓰고,
 * DB 안전망(부분 유일 인덱스, V17)은 API를 거치지 않고 행을 넣어야 보이므로 {@link #insertItem}으로 넣는다.
 */
final class ActionRows {

	private final JdbcTemplate jdbc;

	ActionRows(DataSource dataSource) {
		this.jdbc = new JdbcTemplate(dataSource);
	}

	/** {@code action_items} 한 줄 */
	record Item(String publicId, int slot, String status, String content, String originalContent) {
	}

	/** {@code action_suggestion_states} 한 줄 */
	record State(String status, int attempt, int regenerationsUsed, int llmCallsUsed) {
	}

	/** 이 세션(se_…)의 {@code action_items}, {@code slot} → {@code id} 순 */
	List<Item> items(String sessionPublicId) {
		return jdbc.query("""
				SELECT a.public_id, a.slot, a.status, a.content, a.original_content
				FROM action_items a JOIN reading_sessions s ON s.id = a.session_id
				WHERE s.public_id = ?
				ORDER BY a.slot, a.id
				""", (rs, i) -> new Item(rs.getString(1), rs.getInt(2), rs.getString(3), rs.getString(4),
				rs.getString(5)), sessionPublicId);
	}

	/** 이 세션(se_…)의 이 상태인 {@code action_items}, {@code slot} 순 */
	List<Item> items(String sessionPublicId, String status) {
		return items(sessionPublicId).stream().filter(item -> item.status().equals(status)).toList();
	}

	/** 이 세션(se_…)의 상태 행. 없으면 null */
	State state(String sessionPublicId) {
		List<State> rows = jdbc.query("""
				SELECT st.status, st.attempt, st.regenerations_used, st.llm_calls_used
				FROM action_suggestion_states st JOIN reading_sessions s ON s.id = st.session_id
				WHERE s.public_id = ?
				""", (rs, i) -> new State(rs.getString(1), rs.getInt(2), rs.getInt(3), rs.getInt(4)), sessionPublicId);
		return rows.isEmpty() ? null : rows.get(0);
	}

	/** 이 세션(se_…)의 제안 상태. 행이 없으면 {@code none}(spec "제안 상태": 행 없음과 {@code none}은 같은 뜻) */
	String statusOrNone(String sessionPublicId) {
		State state = state(sessionPublicId);
		return state == null ? "none" : state.status();
	}

	/** 이 세션(se_…)의 {@code highlights} 행을 (public_id, text, review_status, deleted_at)으로, {@code id} 순 */
	List<Map<String, Object>> highlights(String sessionPublicId) {
		return jdbc.queryForList("""
				SELECT h.public_id, h.text, h.edited_text, h.review_status, h.deleted_at
				FROM highlights h JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ?
				ORDER BY h.id
				""", sessionPublicId);
	}

	/** 이 문장(hl_…)을 지운 것으로({@code deleted_at = 지금}). 문장 지우기 API가 아직 없다 */
	void deleteHighlight(String highlightPublicId) {
		int updated = jdbc.update("UPDATE highlights SET deleted_at = ? WHERE public_id = ?",
				Timestamp.from(TestClock.START), highlightPublicId);
		if (updated != 1) {
			throw new IllegalStateException("문장 행이 없다: " + highlightPublicId);
		}
	}

	/** 이 세션(se_…)에 이 {@code slot}·{@code status}의 {@code action_items} 행을 API를 거치지 않고 넣는다 */
	void insertItem(String sessionPublicId, int slot, String status) {
		Timestamp now = Timestamp.from(TestClock.START);
		jdbc.update("""
				INSERT INTO action_items
				    (public_id, user_id, session_id, book_id, slot, status, content, original_content, created_at, updated_at)
				SELECT ?, s.user_id, s.id, s.book_id, ?, ?, '직접 넣은 제안', '직접 넣은 제안', ?, ?
				FROM reading_sessions s WHERE s.public_id = ?
				""", "ac_" + UUID.randomUUID().toString().replace("-", ""), slot, status, now, now, sessionPublicId);
	}

	/** 이 제안(ac_…)의 {@code status}를 바꾼다 */
	void setItemStatus(String itemPublicId, String status) {
		int updated = jdbc.update("UPDATE action_items SET status = ? WHERE public_id = ?", status, itemPublicId);
		if (updated != 1) {
			throw new IllegalStateException("제안 행이 없다: " + itemPublicId);
		}
	}

	/**
	 * 이 세션(se_…)의 상태 행을 {@code generating}인 채로 넣는다. 제안 받기 도중 서버가 죽어 되돌리지 못한 상태다. API로는 만들 수 없다:
	 * 살아 있는 서버는 LLM 제한 시간이 지나면 늘 상태를 되돌리기 때문이다(spec "제안 상태"의 "실패"). 상태 행이 아직 없는 세션에만 쓴다.
	 */
	void insertStuckGenerating(String sessionPublicId, int attempt, java.time.Instant startedAt, int llmCallsUsed) {
		Timestamp started = Timestamp.from(startedAt);
		int inserted = jdbc.update("""
				INSERT INTO action_suggestion_states
				    (session_id, user_id, status, attempt, generating_started_at, llm_calls_used, created_at, updated_at)
				SELECT s.id, s.user_id, 'generating', ?, ?, ?, ?, ?
				FROM reading_sessions s WHERE s.public_id = ?
				""", attempt, started, llmCallsUsed, started, started, sessionPublicId);
		if (inserted != 1) {
			throw new IllegalStateException("세션 행이 없다: " + sessionPublicId);
		}
	}

	/**
	 * 이 세션(se_…)의 상태 행 {@code status}를 바꾼다. 다시 제안(단위 3)을 볼 때 {@code finished} 세션이 필요한데 finish API는 아직 없다.
	 * 상태 행이 있는 세션에만 쓴다.
	 */
	void setSuggestionStatus(String sessionPublicId, String status) {
		int updated = jdbc.update("""
				UPDATE action_suggestion_states SET status = ?
				WHERE session_id = (SELECT id FROM reading_sessions WHERE public_id = ?)
				""", status, sessionPublicId);
		if (updated != 1) {
			throw new IllegalStateException("상태 행이 없다: " + sessionPublicId);
		}
	}

	/**
	 * 이 세션(se_…)의 상태 행 {@code regenerations_used}·{@code llm_calls_used}를 쓴다. 상한에 닿은 세션(V60)을 API로 만들려면
	 * LLM 호출을 여섯 번 쌓아야 하고, 그 가운데 다시 제안 세 번과 실패를 정확히 섞어야 해서 값을 직접 쓴다. 상태 행이 있는 세션에만 쓴다.
	 */
	void setCounters(String sessionPublicId, int regenerationsUsed, int llmCallsUsed) {
		int updated = jdbc.update("""
				UPDATE action_suggestion_states SET regenerations_used = ?, llm_calls_used = ?
				WHERE session_id = (SELECT id FROM reading_sessions WHERE public_id = ?)
				""", regenerationsUsed, llmCallsUsed, sessionPublicId);
		if (updated != 1) {
			throw new IllegalStateException("상태 행이 없다: " + sessionPublicId);
		}
	}

	/** 이 제안(ac_…)의 {@code saved_at}. 비어 있으면 null. 저장 시각은 API 응답({@code finish})에 나오지 않는다 */
	java.time.Instant savedAt(String itemPublicId) {
		List<Timestamp> rows = jdbc.query("SELECT saved_at FROM action_items WHERE public_id = ?",
				(rs, i) -> rs.getTimestamp(1), itemPublicId);
		if (rows.isEmpty()) {
			throw new IllegalStateException("제안 행이 없다: " + itemPublicId);
		}
		return rows.get(0) == null ? null : rows.get(0).toInstant();
	}

	/**
	 * {@link #insertItem}과 같고, 넣은 행의 {@code public_id}(ac_…)를 돌려준다. {@code generated} 세션에 {@code dismissed} 제안이 있는
	 * 장면(V28)은 API로 만들 수 없다: {@code dismissed}는 finish가 쓰는데, finish를 마치면 세션은 {@code finished}가 된다.
	 */
	String insertItemAndGetId(String sessionPublicId, int slot, String status) {
		String publicId = "ac_" + UUID.randomUUID().toString().replace("-", "");
		Timestamp now = Timestamp.from(TestClock.START);
		int inserted = jdbc.update("""
				INSERT INTO action_items
				    (public_id, user_id, session_id, book_id, slot, status, content, original_content, created_at, updated_at)
				SELECT ?, s.user_id, s.id, s.book_id, ?, ?, '직접 넣은 제안', '직접 넣은 제안', ?, ?
				FROM reading_sessions s WHERE s.public_id = ?
				""", publicId, slot, status, now, now, sessionPublicId);
		if (inserted != 1) {
			throw new IllegalStateException("세션 행이 없다: " + sessionPublicId);
		}
		return publicId;
	}

	/** {@code action_items} 한 줄의 저장·완료·삭제 칸. 목록·상세 테스트(단위 5)가 행이 바뀌지 않았는지 본다 */
	record Saved(long id, String status, String content, String originalContent, java.time.Instant savedAt,
			java.time.Instant doneAt, java.time.Instant deletedAt) {
	}

	/** 이 해보기(ac_…)의 행. {@code done_at}·{@code deleted_at}·내부 {@code id}는 API로 다 보이지 않는다 */
	Saved saved(String itemPublicId) {
		List<Saved> rows = jdbc.query("""
				SELECT id, status, content, original_content, saved_at, done_at, deleted_at
				FROM action_items WHERE public_id = ?
				""", (rs, i) -> new Saved(rs.getLong(1), rs.getString(2), rs.getString(3), rs.getString(4),
				instant(rs.getTimestamp(5)), instant(rs.getTimestamp(6)), instant(rs.getTimestamp(7))), itemPublicId);
		if (rows.isEmpty()) {
			throw new IllegalStateException("제안 행이 없다: " + itemPublicId);
		}
		return rows.get(0);
	}

	/** 이 해보기(ac_…)를 지운 것으로({@code deleted_at = at}). 해보기 지우기 API(MY-09)는 다음 단위라 아직 없다 */
	void deleteAction(String itemPublicId, java.time.Instant at) {
		int updated = jdbc.update("UPDATE action_items SET deleted_at = ? WHERE public_id = ?", Timestamp.from(at),
				itemPublicId);
		if (updated != 1) {
			throw new IllegalStateException("제안 행이 없다: " + itemPublicId);
		}
	}

	/** 이 문장(hl_…)의 {@code edited_text}를 쓴다. 문장 고치기 API(MY-05)가 아직 없다 */
	void editHighlight(String highlightPublicId, String editedText) {
		int updated = jdbc.update("UPDATE highlights SET edited_text = ? WHERE public_id = ?", editedText,
				highlightPublicId);
		if (updated != 1) {
			throw new IllegalStateException("문장 행이 없다: " + highlightPublicId);
		}
	}

	private static java.time.Instant instant(Timestamp ts) {
		return ts == null ? null : ts.toInstant();
	}

}
