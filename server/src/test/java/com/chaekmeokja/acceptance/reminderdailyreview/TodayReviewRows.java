package com.chaekmeokja.acceptance.reminderdailyreview;

import com.chaekmeokja.acceptance.support.TestClock;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.locks.LockSupport;
import java.util.function.Supplier;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 서재의 오늘의 복습을 DB에서 함께 본다.
 * <ul>
 * <li>{@code reviews} 행의 {@code public_id}와 {@code highlight_id}: 응답의 {@code reviewId}가 그날 행 것인지, 책을 지운 뒤
 * {@code highlight_id}가 정말 null이 됐는지(SET NULL)는 API로 볼 수 없다</li>
 * <li>겹치게 하기(V7): 작업과 {@code GET /library}가 "모두 행이 없다고 본 뒤" 만들게 하는 장면은 API로 만들 수 없다. 그래서 테스트가 그날 행을
 * 커밋하지 않은 채 넣어 유일 인덱스 {@code (user_id, review_date)}를 잡고, 요청이 모두 그 행 뒤에서 기다리는 것을 {@code pg_locks}로 본 뒤
 * 되돌린다. 되돌린 행은 남지 않으므로 그 뒤 행은 서버가 만든 것뿐이다</li>
 * </ul>
 */
final class TodayReviewRows {

    /** {@code reviews} 행 하나. {@code reviewId}는 공개 ID(rv_…), {@code highlightRowId}는 칸 {@code highlight_id} 값 그대로(null 가능) */
    record Raw(LocalDate reviewDate, String reviewId, Long highlightRowId) {}

    private static final Duration WAIT = Duration.ofSeconds(10);

    private final DataSource dataSource;

    private final JdbcTemplate jdbc;

    TodayReviewRows(DataSource dataSource) {
        this.dataSource = dataSource;
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사용자(us_…)의 {@code reviews} 행, {@code review_date} 순 */
    List<Raw> raw(String userPublicId) {
        return jdbc.query(
                """
				SELECT r.review_date, r.public_id, r.highlight_id
				FROM reviews r JOIN users u ON u.id = r.user_id
				WHERE u.public_id = ?
				ORDER BY r.review_date
				""",
                (rs, i) -> new Raw(
                        rs.getObject("review_date", LocalDate.class),
                        rs.getString("public_id"),
                        rs.getObject("highlight_id", Long.class)),
                userPublicId);
    }

    /** 이 사용자(us_…)의 이 날짜 행의 공개 ID(rv_…). 행이 하나가 아니면 준비 실패 */
    String reviewId(String userPublicId, LocalDate reviewDate) {
        List<String> ids = jdbc.queryForList("""
				SELECT r.public_id FROM reviews r JOIN users u ON u.id = r.user_id
				WHERE u.public_id = ? AND r.review_date = ?
				""", String.class, userPublicId, reviewDate);
        if (ids.size() != 1) {
            throw new IllegalStateException("그날 행이 하나가 아니다: " + ids.size());
        }
        return ids.get(0);
    }

    /**
     * 이 사용자의 이 날짜 행을 커밋하지 않고 넣어 둔 채 {@code requests}를 돌리고, {@code waiters}개가 그 행 뒤에서 기다리면 되돌린다.
     * 요청이 그 행을 기다리지 않고 끝나면(예: 행을 만들지 않음) 기다리지 않고 그대로 되돌린 뒤 결과를 돌려준다.
     *
     * @return 기다린 요청 수(되돌리기 직전에 본 값)와 {@code requests}의 결과
     */
    <T> Held<T> holdRowWhile(String userPublicId, LocalDate reviewDate, int waiters, Supplier<T> requests) {
        CompletableFuture<T> running;
        int seen;
        try (Connection holder = dataSource.getConnection()) {
            holder.setAutoCommit(false);
            try {
                insertUncommitted(holder, userPublicId, reviewDate);
                running = CompletableFuture.supplyAsync(requests);
                seen = awaitWaiting(holder, waiters, running);
            } finally {
                holder.rollback();
            }
        } catch (SQLException e) {
            throw new IllegalStateException("그날 행을 잡지 못했다", e);
        }
        return new Held<>(seen, running.join());
    }

    record Held<T>(int waited, T result) {}

    private static void insertUncommitted(Connection connection, String userPublicId, LocalDate reviewDate)
            throws SQLException {
        Timestamp now = Timestamp.from(TestClock.START);
        try (PreparedStatement insert = connection.prepareStatement("""
				INSERT INTO reviews (public_id, user_id, highlight_id, review_date, created_at, updated_at)
				SELECT ?, u.id, NULL, ?, ?, ? FROM users u WHERE u.public_id = ?
				""")) {
            insert.setString(1, "rv_hold" + UUID.randomUUID().toString().replace("-", ""));
            insert.setObject(2, reviewDate);
            insert.setTimestamp(3, now);
            insert.setTimestamp(4, now);
            insert.setString(5, userPublicId);
            if (insert.executeUpdate() != 1) {
                throw new IllegalStateException("준비: 사용자가 없다");
            }
        }
    }

    private static int awaitWaiting(Connection connection, int waiters, CompletableFuture<?> running)
            throws SQLException {
        Instant deadline = Instant.now().plus(WAIT);
        int seen = waiting(connection);
        while (seen < waiters) {
            if (running.isDone()) {
                return seen;
            }
            if (Instant.now().isAfter(deadline)) {
                return seen;
            }
            LockSupport.parkNanos(Duration.ofMillis(10).toNanos());
            seen = waiting(connection);
        }
        return seen;
    }

    /** 이 연결의 트랜잭션(넣어 둔 행)을 기다리는 잠금 수 */
    private static int waiting(Connection connection) throws SQLException {
        try (PreparedStatement select = connection.prepareStatement("""
				SELECT count(*) FROM pg_locks w
				WHERE w.locktype = 'transactionid' AND NOT w.granted
				AND w.transactionid = (SELECT l.transactionid FROM pg_locks l
					WHERE l.locktype = 'transactionid' AND l.granted AND l.pid = pg_backend_pid() LIMIT 1)
				""");
                ResultSet rs = select.executeQuery()) {
            rs.next();
            return rs.getInt(1);
        }
    }
}
