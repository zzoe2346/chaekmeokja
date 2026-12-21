package com.chaekmeokja.acceptance.drawer;

import com.chaekmeokja.acceptance.support.Concurrently;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.locks.LockSupport;
import java.util.function.IntFunction;
import javax.sql.DataSource;

/**
 * 세션 행을 테스트가 먼저 잠그고({@code FOR UPDATE}), 요청 여러 개가 모두 그 잠금을 기다릴 때 놓는다.
 * <p>
 * API만으로는 "두 요청이 모두 세션 행을 읽기 전에 겹친다"를 만들 수 없어 여기서 대신한다. 기다리는 요청은
 * {@code pg_locks}로 센다.
 */
final class SessionRowLock {

    private static final Duration WAIT = Duration.ofSeconds(10);

    private SessionRowLock() {}

    /** {@code task(i)}를 스레드 {@code threads}개에서 보내고, 모두 이 세션 행을 기다릴 때 놓는다. 결과는 i 순서 */
    static <T> List<T> run(DataSource dataSource, String sessionPublicId, int threads, IntFunction<T> task) {
        CompletableFuture<List<T>> running;
        try (Connection holder = dataSource.getConnection()) {
            holder.setAutoCommit(false);
            try (PreparedStatement lock =
                    holder.prepareStatement("SELECT id FROM reading_sessions WHERE public_id = ? FOR UPDATE")) {
                lock.setString(1, sessionPublicId);
                lock.executeQuery().close();
            }
            try {
                running = CompletableFuture.supplyAsync(() -> Concurrently.run(threads, task));
                awaitWaiting(holder, threads, running);
            } finally {
                holder.rollback();
            }
        } catch (SQLException e) {
            throw new IllegalStateException("세션 행을 잠그지 못했다", e);
        }
        return running.join();
    }

    private static void awaitWaiting(Connection holder, int threads, CompletableFuture<?> running) throws SQLException {
        Instant deadline = Instant.now().plus(WAIT);
        while (waiting(holder) < threads) {
            if (running.isDone()) {
                running.join(); // 요청이 실패했으면 그 예외를 던진다
                throw new IllegalStateException("요청이 세션 행을 기다리기 전에 끝났다");
            }
            if (Instant.now().isAfter(deadline)) {
                throw new IllegalStateException("요청이 세션 행 잠금 앞에 다 서지 않았다");
            }
            LockSupport.parkNanos(Duration.ofMillis(20).toNanos());
        }
    }

    /**
     * 세션 행 잠금을 기다리는 다른 백엔드 수. 첫 요청은 이 연결의 트랜잭션 ID를({@code transactionid}), 뒤 요청은 앞 요청이 잡은
     * 행 잠금 차례를({@code tuple}) 기다린다. {@code pg_stat_activity}는 트랜잭션 안에서 처음 읽은 값을 다시 주므로
     * {@code pg_locks}로 센다.
     */
    private static int waiting(Connection holder) throws SQLException {
        try (PreparedStatement select = holder.prepareStatement("""
				SELECT count(DISTINCT pid) FROM pg_locks
				WHERE NOT granted AND pid <> pg_backend_pid()
				  AND ((locktype = 'transactionid' AND transactionid = pg_current_xact_id_if_assigned()::text::xid)
				    OR (locktype = 'tuple' AND relation = 'reading_sessions'::regclass))
				""")) {
            try (ResultSet rs = select.executeQuery()) {
                rs.next();
                return rs.getInt(1);
            }
        }
    }
}
