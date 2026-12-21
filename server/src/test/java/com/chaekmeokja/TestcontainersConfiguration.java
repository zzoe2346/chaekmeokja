package com.chaekmeokja;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.annotation.Bean;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

/**
 * 통합·인수 테스트가 쓰는 실제 PostgreSQL(pgvector). H2를 쓰지 않는다. 운영과 같은 SQL·pgvector로 확인한다.
 * <p>
 * 컨테이너를 static으로 두어, 설정이 달라 스프링 컨텍스트가 여러 개 떠도 DB 컨테이너는 하나만 띄운다.
 */
@TestConfiguration(proxyBeanMethods = false)
public class TestcontainersConfiguration {

    static final PostgreSQLContainer POSTGRES = new PostgreSQLContainer(
            DockerImageName.parse("pgvector/pgvector:pg16").asCompatibleSubstituteFor("postgres"));

    @Bean
    @ServiceConnection
    PostgreSQLContainer postgresContainer() {
        return POSTGRES;
    }
}
