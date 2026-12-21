package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;

@SpringBootTest
@Import(TestcontainersConfiguration.class)
class ApplicationStartupTest {

    @Autowired
    JdbcTemplate jdbc;

    @Test
    @DisplayName("컨텍스트가 뜨고 Flyway V1이 적용된다: vector 확장과 users 표")
    void flywayAppliesInitialSchema() {
        // 마지막 버전이 아니라 V1이 성공했는지를 본다. 기능마다 새 버전 파일이 더해진다
        assertThat(jdbc.queryForObject(
                        "select count(*) from flyway_schema_history where version = '1' and success", Integer.class))
                .isEqualTo(1);
        assertThat(jdbc.queryForObject("select count(*) from pg_extension where extname = 'vector'", Integer.class))
                .isEqualTo(1);
        assertThat(jdbc.queryForList(
                        "select column_name from information_schema.columns where table_name = 'users'", String.class))
                .contains("id", "public_id", "email", "review_enabled", "deleted_at");
    }
}
