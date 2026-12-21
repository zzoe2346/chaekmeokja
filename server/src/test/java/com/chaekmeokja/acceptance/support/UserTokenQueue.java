package com.chaekmeokja.acceptance.support;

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
 * 한 사용자의 토큰 요청 여러 개를 서버의 사용자 단위 잠금({@code UserTokenLock}) 앞에 모두 세운 뒤 한꺼번에 놓는다.
 * <p>
 * API만으로는 "모두 토큰을 읽은 뒤 겹친다"를 만들 수 없어 여기서 대신한다. {@link Concurrently}로 동시에 보내도 한 요청이
 * 이긴 요청의 커밋 뒤에 토큰을 읽을 수 있고, 서버는 그것을 동시가 아닌 재사용(탈취)으로 본다(유예 없음).
 * 그래서 테스트가 그 잠금(PostgreSQL advisory lock)을 먼저 잡고, 요청이 모두 잠금을 기다리는 것을 {@code pg_locks}로 본 뒤 놓는다.
 * 서버는 토큰을 읽은 뒤에 잠그므로, 기다리는 요청은 모두 살아 있는 토큰을 읽은 것이다.
 * <p>
 * 잠금 키는 서버와 같아야 한다: {@code (1001, Long.hashCode(users.id))}.
 */
public final class UserTokenQueue {

    private static final int NAMESPACE = 1001;

    private static final Duration WAIT = Duration.ofSeconds(10);

    private UserTokenQueue() {}

    /** {@code task(i)}를 스레드 {@code threads}개에서 보내고, 모두 잠금을 기다릴 때 놓는다. 결과는 i 순서 */
    public static <T> List<T> run(DataSource dataSource, String userPublicId, int threads, IntFunction<T> task) {
        CompletableFuture<List<T>> running;
        try (Connection holder = dataSource.getConnection()) {
            holder.setAutoCommit(false);
            int key = Long.hashCode(userId(holder, userPublicId));
            execute(holder, "select pg_advisory_xact_lock(?, ?)", key);
            try {
                running = CompletableFuture.supplyAsync(() -> Concurrently.run(threads, task));
                awaitWaiting(holder, key, threads, running);
            } finally {
                holder.rollback(); // 트랜잭션이 끝나면서 잠금이 풀린다
            }
        } catch (SQLException e) {
            throw new IllegalStateException("사용자 잠금을 잡지 못했다", e);
        }
        return running.join();
    }

    private static long userId(Connection connection, String userPublicId) throws SQLException {
        try (PreparedStatement select = connection.prepareStatement("select id from users where public_id = ?")) {
            select.setString(1, userPublicId);
            try (ResultSet rs = select.executeQuery()) {
                if (!rs.next()) {
                    throw new IllegalStateException("없는 사용자다");
                }
                return rs.getLong(1);
            }
        }
    }

    private static void awaitWaiting(Connection connection, int key, int threads, CompletableFuture<?> running)
            throws SQLException {
        Instant deadline = Instant.now().plus(WAIT);
        while (waiting(connection, key) < threads) {
            if (running.isDone()) {
                running.join(); // 요청이 실패했으면 그 예외를 던진다
                throw new IllegalStateException("요청이 잠금을 기다리지 않고 끝났다");
            }
            if (Instant.now().isAfter(deadline)) {
                throw new IllegalStateException("요청이 다 잠금 앞에 서지 않았다: " + waiting(connection, key) + "/" + threads);
            }
            LockSupport.parkNanos(Duration.ofMillis(10).toNanos());
        }
    }

    /** 두 정수 키 advisory lock은 pg_locks에서 classid·objid가 키, objsubid가 2다 */
    private static int waiting(Connection connection, int key) throws SQLException {
        try (PreparedStatement select = connection.prepareStatement("select count(*) from pg_locks "
                + "where locktype = 'advisory' and classid = ? and objid = ? and objsubid = 2 and not granted")) {
            select.setInt(1, NAMESPACE);
            select.setInt(2, key);
            try (ResultSet rs = select.executeQuery()) {
                rs.next();
                return rs.getInt(1);
            }
        }
    }

    private static void execute(Connection connection, String sql, int key) throws SQLException {
        try (PreparedStatement statement = connection.prepareStatement(sql)) {
            statement.setInt(1, NAMESPACE);
            statement.setInt(2, key);
            statement.execute();
        }
    }
}
