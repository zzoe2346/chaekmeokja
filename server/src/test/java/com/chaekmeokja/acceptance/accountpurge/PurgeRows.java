package com.chaekmeokja.acceptance.accountpurge;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 계정 완전 삭제(docs/work/2026-11-14-user-account-purge/spec.md "지우는 곳")의 결과를 DB에서 직접 본다. 지운 계정은 로그인할 수 없고
 * 행이 지워졌는지 읽는 API가 없어, 내부 사용자 ID(bigint)로 표마다 행을 센다.
 * <p>
 * API로 만들 수 없어 직접 쓰는 것:
 * <ul>
 * <li>해보기·출처·제안 상태({@link #insertAction}): 해보기 제안은 LLM을 부르는데, 이 패키지는 {@code AcceptanceTest} 컨텍스트를 그대로 써서
 * (컨텍스트를 늘리지 않으려고) LLM 가짜가 없다. 칸은 V10__action.sql 그대로다</li>
 * <li>AI 교정 횟수({@link #insertAiUsage}): 같은 이유(LLM)</li>
 * <li>워커가 임대한 작업({@link #leaseAnalyzeJob}): 워커가 쓰는 상태라 API가 없다(ADR 0011)</li>
 * <li>지우기 실패({@link #blockSessionDelete}): 테스트 DB 트리거. 실패를 일으키는 API가 없다(spec V5)</li>
 * <li>다른 서버가 잡은 계정({@link #lockUser}): 다른 연결로 {@code users} 행을 잡는다(spec V6)</li>
 * </ul>
 */
final class PurgeRows {

	/** spec "설정"의 {@code account-purge-after}(1d). 테스트 시작 때 남은 지운 계정을 비우는 데만 쓴다({@link PurgeSetup#drain}) */
	static final Duration PURGE_AFTER = Duration.ofDays(1);

	/** spec "지우는 곳" 표의 표마다, 이 사용자의 행 수를 세는 SQL. {@code ?}는 모두 내부 사용자 ID */
	private static final Map<String, String> BY_USER = new LinkedHashMap<>();

	static {
		BY_USER.put("users", "SELECT count(*) FROM users WHERE id = ?");
		BY_USER.put("books", "SELECT count(*) FROM books WHERE user_id = ?");
		BY_USER.put("reading_sessions", "SELECT count(*) FROM reading_sessions WHERE user_id = ?");
		BY_USER.put("page_images", "SELECT count(*) FROM page_images WHERE user_id = ?");
		BY_USER.put("processing_jobs", """
				SELECT count(*) FROM processing_jobs
				WHERE image_id IN (SELECT id FROM page_images WHERE user_id = ?)
				   OR highlight_id IN (SELECT id FROM highlights WHERE user_id = ?)
				""");
		BY_USER.put("page_sentences",
				"SELECT count(*) FROM page_sentences s JOIN page_images p ON p.id = s.image_id WHERE p.user_id = ?");
		BY_USER.put("review_drafts",
				"SELECT count(*) FROM review_drafts d JOIN page_images p ON p.id = d.image_id WHERE p.user_id = ?");
		BY_USER.put("highlights", "SELECT count(*) FROM highlights WHERE user_id = ?");
		BY_USER.put("action_items", "SELECT count(*) FROM action_items WHERE user_id = ?");
		BY_USER.put("action_sources",
				"SELECT count(*) FROM action_sources s JOIN action_items a ON a.id = s.action_id WHERE a.user_id = ?");
		BY_USER.put("action_suggestion_states", "SELECT count(*) FROM action_suggestion_states WHERE user_id = ?");
		BY_USER.put("ai_correction_usage", "SELECT count(*) FROM ai_correction_usage WHERE user_id = ?");
		BY_USER.put("reviews", "SELECT count(*) FROM reviews WHERE user_id = ?");
		BY_USER.put("idempotency_keys", "SELECT count(*) FROM idempotency_keys WHERE user_id = ?");
		BY_USER.put("refresh_tokens", "SELECT count(*) FROM refresh_tokens WHERE user_id = ?");
		BY_USER.put("auth_providers", "SELECT count(*) FROM auth_providers WHERE user_id = ?");
		BY_USER.put("user_agreements", "SELECT count(*) FROM user_agreements WHERE user_id = ?");
		BY_USER.put("devices", "SELECT count(*) FROM devices WHERE user_id = ?");
	}

	private final DataSource dataSource;

	private final JdbcTemplate jdbc;

	PurgeRows(DataSource dataSource) {
		this.dataSource = dataSource;
		this.jdbc = new JdbcTemplate(dataSource);
	}

	/** 이 사용자(us_…)의 내부 ID. 행이 지워진 뒤에도 셀 수 있게 지우기 전에 받아 둔다 */
	long internalId(String userPublicId) {
		return jdbc.queryForObject("SELECT id FROM users WHERE public_id = ?", Long.class, userPublicId);
	}

	/** 표 이름 → 이 사용자의 행 수(spec "지우는 곳" 표의 모든 표, 순서 고정) */
	Map<String, Long> counts(long userId) {
		Map<String, Long> counts = new LinkedHashMap<>();
		BY_USER.forEach((table, sql) -> {
			Object[] args = new Object[(int) sql.chars().filter(c -> c == '?').count()];
			java.util.Arrays.fill(args, userId);
			counts.put(table, jdbc.queryForObject(sql, Long.class, args));
		});
		return counts;
	}

	/** 이 사용자의 이 표 행 수({@link #counts}의 한 칸) */
	long count(long userId, String table) {
		return counts(userId).get(table);
	}

	/** 지우기 전에 받아 두는 이 사용자 행의 ID들. 사용자 행이 사라진 뒤 ID로 남은 행을 찾는다 */
	record Owned(List<Long> imageIds, List<Long> highlightIds, List<Long> actionIds, List<Long> jobIds,
			List<String> storageKeys) {
	}

	Owned owned(long userId) {
		return new Owned(jdbc.queryForList("SELECT id FROM page_images WHERE user_id = ?", Long.class, userId),
				jdbc.queryForList("SELECT id FROM highlights WHERE user_id = ?", Long.class, userId),
				jdbc.queryForList("SELECT id FROM action_items WHERE user_id = ?", Long.class, userId),
				jdbc.queryForList("""
						SELECT id FROM processing_jobs
						WHERE image_id IN (SELECT id FROM page_images WHERE user_id = ?)
						   OR highlight_id IN (SELECT id FROM highlights WHERE user_id = ?)
						""", Long.class, userId, userId),
				jdbc.queryForList("SELECT storage_key FROM page_images WHERE user_id = ?", String.class, userId));
	}

	/** 이 표에서 이 칸이 이 ID들 가운데 하나인 행 수. 표와 칸 이름은 테스트가 정한 상수다 */
	long countIn(String table, String column, List<Long> ids) {
		long count = 0;
		for (Long id : ids) {
			count += jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE " + column + " = ?", Long.class, id);
		}
		return count;
	}

	/** {@code storage_deletions}에 이 키가 있는 줄 수 */
	long deletionsOf(String storageKey) {
		return jdbc.queryForObject("SELECT count(*) FROM storage_deletions WHERE storage_key = ?", Long.class,
				storageKey);
	}

	/** 이 사용자의 열린 세션 수 */
	long openSessions(long userId) {
		return jdbc.queryForObject("SELECT count(*) FROM reading_sessions WHERE user_id = ? AND status = 'open'",
				Long.class, userId);
	}

	/** 이 사용자의 기다리는({@code queued}) {@code embed_highlight} 작업 수 */
	long queuedEmbedJobs(long userId) {
		return jdbc.queryForObject("""
				SELECT count(*) FROM processing_jobs
				WHERE job_type = 'embed_highlight' AND status = 'queued'
				  AND highlight_id IN (SELECT id FROM highlights WHERE user_id = ?)
				""", Long.class, userId);
	}

	/** 지운 지 {@code account-purge-after}가 지난 계정 수(모든 사용자). {@link PurgeSetup#drain}이 남은 것을 비울 때 본다 */
	long purgeableAccounts(Instant now) {
		return jdbc.queryForObject("SELECT count(*) FROM users WHERE deleted_at IS NOT NULL AND deleted_at <= ?",
				Long.class, Timestamp.from(now.minus(PURGE_AFTER)));
	}

	/** 이 세션(se_…)에 해보기 하나(저장한 {@code todo}), 그 출처 문장 하나, 제안 상태({@code finished})를 넣는다 */
	void insertAction(long userId, String sessionPublicId, String highlightPublicId, String content, Instant at) {
		Map<String, Object> session = jdbc.queryForMap("SELECT id, book_id FROM reading_sessions WHERE public_id = ?",
				sessionPublicId);
		long highlightId = jdbc.queryForObject("SELECT id FROM highlights WHERE public_id = ?", Long.class,
				highlightPublicId);
		Timestamp time = Timestamp.from(at);
		jdbc.update("""
				INSERT INTO action_suggestion_states (session_id, user_id, status, attempt, generated_at, created_at, updated_at)
				VALUES (?, ?, 'finished', 1, ?, ?, ?)
				""", session.get("id"), userId, time, time, time);
		long actionId = jdbc.queryForObject("""
				INSERT INTO action_items
				    (public_id, user_id, session_id, book_id, slot, status, content, original_content, saved_at, created_at, updated_at)
				VALUES (?, ?, ?, ?, 1, 'todo', ?, ?, ?, ?, ?)
				RETURNING id
				""", Long.class, "ac_" + UUID.randomUUID().toString().replace("-", ""), userId, session.get("id"),
				session.get("book_id"), content, content, time, time, time);
		jdbc.update("INSERT INTO action_sources (action_id, highlight_id, position) VALUES (?, ?, 0)", actionId,
				highlightId);
	}

	/** 이 사용자의 그날(UTC) AI 교정 횟수 행 */
	void insertAiUsage(long userId, Instant at) {
		jdbc.update("INSERT INTO ai_correction_usage (user_id, usage_date, count, updated_at) VALUES (?, ?, 3, ?)",
				userId, LocalDate.ofInstant(at, ZoneOffset.UTC), Timestamp.from(at));
	}

	/** 워커가 이 사진(ph_…)의 {@code analyze_photo} 작업을 가져간 것처럼({@code processing}, 임대 {@code lockedUntil}까지). 작업 ID */
	long leaseAnalyzeJob(String photoPublicId, Instant now, Instant lockedUntil) {
		return jdbc.queryForObject("""
				UPDATE processing_jobs SET status = 'processing', attempts = attempts + 1, locked_until = ?, updated_at = ?
				WHERE job_type = 'analyze_photo' AND image_id = (SELECT id FROM page_images WHERE public_id = ?)
				RETURNING id
				""", Long.class, Timestamp.from(lockedUntil), Timestamp.from(now), photoPublicId);
	}

	/** 이 작업의 {@code status}와 {@code locked_until}. 행이 없으면 빈 목록 */
	List<Map<String, Object>> job(long jobId) {
		return jdbc.queryForList("SELECT status, locked_until FROM processing_jobs WHERE id = ?", jobId);
	}

	/**
	 * 이 사용자의 {@code reading_sessions} 행을 지우면 예외를 내는 트리거를 건다(spec V5 "테스트 DB 트리거"). 다른 사용자의 행은 그대로 지워진다.
	 * DB는 모든 테스트가 같이 쓰므로 닫으면(try-with-resources) 트리거와 함수를 지운다.
	 */
	Blocker blockSessionDelete(long userId) {
		String name = "purge_test_block_" + userId;
		jdbc.execute("CREATE FUNCTION " + name + "() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN IF OLD.user_id = "
				+ userId + " THEN RAISE EXCEPTION 'purge test block'; END IF; RETURN OLD; END $$");
		jdbc.execute("CREATE TRIGGER " + name + " BEFORE DELETE ON reading_sessions FOR EACH ROW EXECUTE FUNCTION "
				+ name + "()");
		return new Blocker(jdbc, name);
	}

	/** {@link #blockSessionDelete}의 트리거. 닫으면 지운다 */
	record Blocker(JdbcTemplate jdbc, String name) implements AutoCloseable {

		@Override
		public void close() {
			jdbc.execute("DROP TRIGGER IF EXISTS " + name + " ON reading_sessions");
			jdbc.execute("DROP FUNCTION IF EXISTS " + name + "()");
		}

	}

	/**
	 * 다른 연결에서 이 사용자의 {@code users} 행을 {@code FOR UPDATE}로 잡는다(다른 서버가 이 계정을 지우는 중인 장면, spec V6).
	 * 닫으면 되돌리고 놓는다.
	 */
	HeldLock lockUser(long userId) {
		try {
			Connection connection = dataSource.getConnection();
			connection.setAutoCommit(false);
			try (PreparedStatement select = connection.prepareStatement("SELECT id FROM users WHERE id = ? FOR UPDATE")) {
				select.setLong(1, userId);
				select.executeQuery().close();
			}
			return new HeldLock(connection);
		}
		catch (SQLException e) {
			throw new IllegalStateException("users 행을 잡지 못했다", e);
		}
	}

	/** {@link #lockUser}가 잡은 연결 */
	record HeldLock(Connection connection) implements AutoCloseable {

		@Override
		public void close() {
			try (connection) {
				connection.rollback();
			}
			catch (SQLException e) {
				throw new IllegalStateException("잡은 행을 놓지 못했다", e);
			}
		}

	}

}
