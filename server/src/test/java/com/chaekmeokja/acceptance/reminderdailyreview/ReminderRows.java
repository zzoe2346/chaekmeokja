package com.chaekmeokja.acceptance.reminderdailyreview;

import com.chaekmeokja.acceptance.support.TestClock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 오늘의 복습 표({@code reviews})를 DB에서 직접 읽는다.
 * <ul>
 * <li>{@code reviews} 행: 단위 1에는 행을 읽는 API가 없다({@code todayReview}는 단위 2). 그날의 문장은 행의 {@code highlight_id}로 본다</li>
 * <li>문장 ID 찾기: 완료 응답은 {@code confirmed} ID만 주고 글과 짝짓지 않으며, {@code dismissed} 행은 읽는 API가 없다</li>
 * <li>사용자 행 넣기·지우기(V54): 계정 완전 삭제 작업은 미뤘다. 가입하면 auth 표 행이 생겨 {@code users}를 지울 수 없으므로,
 * 다른 표에 행이 없는 사용자를 {@code users}에 바로 넣고 지운다</li>
 * </ul>
 */
final class ReminderRows {

    /** {@code reviews} 행 하나. {@code highlightId}는 문장의 공개 ID(hl_…)이고 그날 복습이 없으면 null */
    record Row(LocalDate reviewDate, String highlightId, Instant createdAt) {}

    private final JdbcTemplate jdbc;

    ReminderRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사용자(us_…)의 {@code reviews} 행, {@code review_date} 순 */
    List<Row> rows(String userPublicId) {
        return jdbc.query(
                """
				SELECT r.review_date, h.public_id AS highlight_public_id, r.created_at
				FROM reviews r
				JOIN users u ON u.id = r.user_id
				LEFT JOIN highlights h ON h.id = r.highlight_id
				WHERE u.public_id = ?
				ORDER BY r.review_date
				""",
                (rs, i) -> new Row(
                        rs.getObject("review_date", LocalDate.class),
                        rs.getString("highlight_public_id"),
                        rs.getTimestamp("created_at").toInstant()),
                userPublicId);
    }

    /** 이 세션(se_…)에서 이 상태({@code confirmed}·{@code dismissed})이고 원문이 이 글인 문장의 ID(hl_…) */
    String highlight(String sessionPublicId, String reviewStatus, String text) {
        List<String> ids = jdbc.queryForList("""
				SELECT h.public_id FROM highlights h JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ? AND h.review_status = ? AND h.text = ?
				""", String.class, sessionPublicId, reviewStatus, text);
        if (ids.size() != 1) {
            throw new IllegalStateException("준비: 문장이 하나가 아니다 " + ids.size() + " " + reviewStatus);
        }
        return ids.get(0);
    }

    /** 이 세션(se_…)의 {@code confirmed} 문장 중 원문이 이 글인 것의 ID(hl_…) */
    String confirmed(String sessionPublicId, String text) {
        return highlight(sessionPublicId, "confirmed", text);
    }

    /** {@code reviews} 표의 칸 이름들(information_schema) */
    List<String> reviewColumns() {
        return jdbc.queryForList("""
				SELECT column_name FROM information_schema.columns
				WHERE table_schema = current_schema() AND table_name = 'reviews'
				ORDER BY ordinal_position
				""", String.class);
    }

    /**
     * 다른 표에 행이 없는 살아 있는 사용자를 {@code users}에 바로 넣고 공개 ID(us_…)를 돌려준다. 시간대 {@code Asia/Seoul}, 알림 21:00.
     * 가입(API)은 {@code auth_providers}·{@code refresh_tokens}·{@code user_agreements} 행을 만들어 그 FK가 {@code users} 지우기를 막는다.
     */
    String insertBareUser() {
        String publicId = "us_rvw" + UUID.randomUUID().toString().replace("-", "");
        java.sql.Timestamp now = java.sql.Timestamp.from(TestClock.START);
        jdbc.update("""
				INSERT INTO users (public_id, review_enabled, review_notify_at, time_zone, hide_preview, created_at, updated_at)
				VALUES (?, true, '21:00', 'Asia/Seoul', false, ?, ?)
				""", publicId, now, now);
        return publicId;
    }

    /** 이 사용자(us_…)의 {@code users} 행을 지운다(계정 완전 삭제처럼) */
    void deleteUser(String userPublicId) {
        if (jdbc.update("DELETE FROM users WHERE public_id = ?", userPublicId) != 1) {
            throw new IllegalStateException("준비: 사용자 행이 없다");
        }
    }

    /** 이 사용자 내부 id의 {@code reviews} 행 수. 사용자 행을 지운 뒤에도 셀 수 있게 내부 id로 본다 */
    int reviewCount(long userId) {
        return jdbc.queryForObject("SELECT count(*) FROM reviews WHERE user_id = ?", Integer.class, userId);
    }

    /** 이 사용자(us_…)의 내부 {@code id} */
    long userId(String userPublicId) {
        return jdbc.queryForObject("SELECT id FROM users WHERE public_id = ?", Long.class, userPublicId);
    }
}
