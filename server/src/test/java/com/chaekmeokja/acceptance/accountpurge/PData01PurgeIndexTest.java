package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import java.sql.Connection;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * P-DATA-01 지울 계정을 고르는 쿼리와 기한 넘긴 계정을 세는 쿼리는 지운 계정만 담은 부분 인덱스 {@code ix_users_deleted}를 쓴다.
 * <p>
 * 쿼리 문장은 지우기 작업이 쓰는 모양 그대로 이 테스트가 적는다. 테스트 DB의 {@code users}는 작아 플래너가 늘 Seq Scan을 고르므로,
 * {@code enable_seqscan = off}를 그 트랜잭션에만 건 연결에서 {@code EXPLAIN}한다.
 */
class PData01PurgeIndexTest extends AcceptanceTest {

    private static final String SELECT_PURGEABLE = """
			SELECT id FROM users
			WHERE deleted_at IS NOT NULL AND deleted_at <= TIMESTAMPTZ '2026-11-15 00:00:00+00'
			ORDER BY deleted_at, id LIMIT 20 OFFSET 0
			""";

    private static final String COUNT_OVERDUE = """
			SELECT count(*) FROM users
			WHERE deleted_at IS NOT NULL AND deleted_at <= TIMESTAMPTZ '2026-11-15 00:00:00+00'
			""";

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "P-DATA-01 V4 마이그레이션 뒤 pg_indexes에 ix_users_deleted가 있고 정의에 (deleted_at, id)와 WHERE (deleted_at IS NOT NULL) / enable_seqscan=off인 연결에서 고르기·세기 쿼리의 EXPLAIN이 ix_users_deleted를 씀")
    void purgeQueriesUseDeletedIndex() throws SQLException {
        List<String> definitions = new JdbcTemplate(dataSource)
                .queryForList(
                        "SELECT indexdef FROM pg_indexes WHERE tablename = 'users' AND indexname = 'ix_users_deleted'",
                        String.class);

        assertThat(definitions).hasSize(1);
        assertThat(definitions.getFirst()).contains("(deleted_at, id)").contains("WHERE (deleted_at IS NOT NULL)");

        assertThat(explain(SELECT_PURGEABLE))
                .as("고르기")
                .contains("ix_users_deleted")
                .doesNotContain("Seq Scan");
        assertThat(explain(COUNT_OVERDUE)).as("세기").contains("ix_users_deleted").doesNotContain("Seq Scan");
    }

    /** {@code enable_seqscan = off}를 건 트랜잭션에서 이 쿼리의 {@code EXPLAIN} 결과(줄을 이은 글). 끝에 되돌린다 */
    private String explain(String query) throws SQLException {
        try (Connection connection = dataSource.getConnection()) {
            boolean autoCommit = connection.getAutoCommit();
            connection.setAutoCommit(false);
            try (Statement statement = connection.createStatement()) {
                statement.execute("SET LOCAL enable_seqscan = off");
                List<String> lines = new ArrayList<>();
                try (ResultSet plan = statement.executeQuery("EXPLAIN " + query)) {
                    while (plan.next()) {
                        lines.add(plan.getString(1));
                    }
                }
                return String.join("\n", lines);
            } finally {
                connection.rollback();
                connection.setAutoCommit(autoCommit);
            }
        }
    }
}
