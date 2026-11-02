plugins {
	java
	id("org.springframework.boot") version "4.1.2"
	id("io.spring.dependency-management") version "1.1.7"
}

group = "com.chaekmeokja"
version = "0.0.1-SNAPSHOT"

java {
	toolchain {
		languageVersion = JavaLanguageVersion.of(21)
	}
}

repositories {
	mavenCentral()
}

// Spring Modulith는 Boot 버전에 맞춘다: 2.1.x ↔ Boot 4.1 (ADR 0008, 0009)
extra["springModulithVersion"] = "2.1.2"

dependencies {
	implementation("org.springframework.boot:spring-boot-starter-actuator")
	implementation("org.springframework.boot:spring-boot-starter-data-jpa")
	implementation("org.springframework.boot:spring-boot-starter-flyway")
	implementation("org.springframework.boot:spring-boot-starter-security")
	// 액세스 토큰(JWT) 발급·검증과 애플 identityToken 검증(JWKS). Spring Security의 Nimbus JOSE를 쓴다
	implementation("org.springframework.boot:spring-boot-starter-security-oauth2-resource-server")
	implementation("org.springframework.boot:spring-boot-starter-validation")
	implementation("org.springframework.boot:spring-boot-starter-webmvc")
	implementation("org.flywaydb:flyway-database-postgresql")
	implementation("org.springframework.modulith:spring-modulith-starter-core")
	runtimeOnly("org.postgresql:postgresql")

	testImplementation("org.springframework.boot:spring-boot-starter-test")
	testImplementation("org.springframework.boot:spring-boot-starter-webmvc-test")
	testImplementation("org.springframework.boot:spring-boot-resttestclient")
	testImplementation("org.springframework.boot:spring-boot-testcontainers")
	testImplementation("org.testcontainers:testcontainers-junit-jupiter")
	testImplementation("org.testcontainers:testcontainers-postgresql")
	// ApplicationModules.verify()와 관계도. ArchUnit도 여기서 함께 들어온다(ArchitectureRulesTest가 쓴다)
	testImplementation("org.springframework.modulith:spring-modulith-starter-test")
	testImplementation("org.springframework.modulith:spring-modulith-docs")
	testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

dependencyManagement {
	imports {
		mavenBom("org.springframework.modulith:spring-modulith-bom:${property("springModulithVersion")}")
	}
}

// 인수 테스트는 머지될 때 @Tag("pending")이라 기본 실행에서 뺀다(docs/dev/git.md "리뷰와 머지").
// -PincludePending이면 반대로 pending만 돌린다. 구현 없이 모두 실패하는지 보는 용도다.
val includePending = providers.gradleProperty("includePending").isPresent

tasks.withType<Test> {
	useJUnitPlatform {
		if (includePending) includeTags("pending") else excludeTags("pending")
	}
	// pending 테스트가 하나도 없을 때도 -PincludePending이 실패하지 않게 한다. 0개가 맞는지는 CI의 pending-must-fail.py가 판단한다
	failOnNoDiscoveredTests = !includePending
	filter.isFailOnNoMatchingTests = !includePending
}
