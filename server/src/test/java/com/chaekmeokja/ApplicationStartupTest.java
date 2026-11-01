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
		assertThat(jdbc.queryForObject("select max(version) from flyway_schema_history where success", String.class))
			.isEqualTo("1");
		assertThat(jdbc.queryForObject("select count(*) from pg_extension where extname = 'vector'", Integer.class))
			.isEqualTo(1);
		assertThat(jdbc.queryForList(
				"select column_name from information_schema.columns where table_name = 'users'", String.class))
			.contains("id", "public_id", "email", "review_enabled", "deleted_at");
	}

}
