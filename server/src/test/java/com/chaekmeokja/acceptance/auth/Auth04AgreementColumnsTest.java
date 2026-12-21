package com.chaekmeokja.acceptance.auth;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * AUTH-04 동의 기록 칼럼이 {@code agreed_at} 하나로 정리되고, 옛 행의 확인 시각이 그대로 옮겨진다.
 * <p>
 * API로 만들 수 없어 DB로 직접 하는 것:
 * <ul>
 * <li>칼럼 모양: 읽는 API가 없어 {@code information_schema.columns}로 본다</li>
 * <li>옛 행 옮기기: 칼럼을 바꾸기 전(V14) 상태의 행은 지금 서버로 만들 수 없다. 함께 쓰는 DB를 망가뜨리지 않게, 이 테스트만의 새 스키마를
 * 만들어 Flyway로 V14까지 올리고 행을 넣은 뒤 끝까지 올린다. 끝나면 그 스키마를 지운다(다른 테스트의 {@code information_schema}
 * 조회에 섞이지 않게)</li>
 * </ul>
 */
class Auth04AgreementColumnsTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "AUTH-04 V5 user_agreements 칼럼 → agreed_at 있음(NOT NULL), age_confirmed_at·ai_processing_version 없음 / 대조군: terms_version, privacy_version, created_at 있음 / V14까지 올린 빈 DB에 행 하나를 넣고 끝까지 올림 → 그 행의 agreed_at \"2026-11-02T00:03:05Z\", 행 수 1, 두 버전 그대로")
    void agreementColumnsBecomeAgreedAt() {
        JdbcTemplate jdbc = new JdbcTemplate(dataSource);

        Map<String, String> columns = columnsOf(jdbc, jdbc.queryForObject("SELECT current_schema()", String.class));
        assertThat(columns).containsEntry("agreed_at", "NO");
        assertThat(columns).doesNotContainKeys("age_confirmed_at", "ai_processing_version");
        assertThat(columns).containsKeys("terms_version", "privacy_version", "created_at");

        String schema = "auth04_v5_" + UUID.randomUUID().toString().replace("-", "");
        try {
            migrate(schema, "14");
            // 준비가 V14 상태인지(옛 칼럼이 있는지) 먼저 본다
            assertThat(columnsOf(jdbc, schema)).containsKeys("age_confirmed_at", "ai_processing_version");

            Long userId = jdbc.queryForObject(
                    """
					INSERT INTO %s.users (public_id, created_at, updated_at)
					VALUES (?, '2026-11-02T00:00:00Z'::timestamptz, '2026-11-02T00:00:00Z'::timestamptz)
					RETURNING id
					""".formatted(schema),
                    Long.class,
                    "us_v5" + UUID.randomUUID().toString().replace("-", ""));
            jdbc.update(
                    """
					INSERT INTO %s.user_agreements
					    (user_id, age_confirmed_at, terms_version, privacy_version, ai_processing_version, created_at)
					VALUES (?, ?::timestamptz, ?, ?, ?, ?::timestamptz)
					""".formatted(schema),
                    userId,
                    "2026-11-02T00:03:05Z",
                    "2026-10-01",
                    "2026-10-01",
                    "2026-11-13",
                    "2026-11-02T00:03:05Z");

            migrate(schema, "latest");

            Map<String, String> migrated = columnsOf(jdbc, schema);
            assertThat(migrated).containsEntry("agreed_at", "NO");
            assertThat(migrated).doesNotContainKeys("age_confirmed_at", "ai_processing_version");
            assertThat(migrated).containsKeys("terms_version", "privacy_version", "created_at");

            assertThat(jdbc.queryForObject("SELECT count(*) FROM %s.user_agreements".formatted(schema), Integer.class))
                    .isEqualTo(1);
            Map<String, Object> row = jdbc.queryForMap("""
					SELECT agreed_at, terms_version, privacy_version FROM %s.user_agreements WHERE user_id = ?
					""".formatted(schema), userId);
            assertThat(((java.sql.Timestamp) row.get("agreed_at")).toInstant())
                    .isEqualTo(Instant.parse("2026-11-02T00:03:05Z"));
            assertThat(row.get("terms_version")).isEqualTo("2026-10-01");
            assertThat(row.get("privacy_version")).isEqualTo("2026-10-01");
        } finally {
            jdbc.execute("DROP SCHEMA IF EXISTS " + schema + " CASCADE");
        }
    }

    /** 이 스키마를 서버와 같은 마이그레이션 파일로 target 버전까지 올린다("latest"는 끝까지) */
    private void migrate(String schema, String target) {
        Flyway.configure()
                .dataSource(dataSource)
                .schemas(schema)
                .locations("classpath:db/migration")
                .target(target)
                .load()
                .migrate();
    }

    /** 이 스키마의 {@code user_agreements} 칼럼 이름 → is_nullable("YES"·"NO") */
    private static Map<String, String> columnsOf(JdbcTemplate jdbc, String schema) {
        Map<String, String> columns = new HashMap<>();
        jdbc.query(
                """
				SELECT column_name, is_nullable FROM information_schema.columns
				WHERE table_schema = ? AND table_name = 'user_agreements'
				""",
                rs -> {
                    columns.put(rs.getString("column_name"), rs.getString("is_nullable"));
                },
                schema);
        return columns;
    }
}
