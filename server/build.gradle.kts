plugins {
	java
	id("org.springframework.boot") version "4.1.2"
	id("io.spring.dependency-management") version "1.1.7"
	// 코드 모양 고정. ./gradlew spotlessApply로 고치고 CI는 spotlessCheck로 본다
	id("com.diffplug.spotless") version "8.12.0"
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
	// 운영 지표(/actuator/prometheus, SEO-95). Boot가 버전을 관리한다. 운영 프로필에서 관리 포트(8081)에만 연다(application-ops.yml)
	implementation("io.micrometer:micrometer-registry-prometheus")
	implementation("org.springframework.boot:spring-boot-starter-data-jpa")
	implementation("org.springframework.boot:spring-boot-starter-flyway")
	implementation("org.springframework.boot:spring-boot-starter-security")
	// 액세스 토큰(JWT) 발급·검증과 애플 identityToken 검증(JWKS). Spring Security의 Nimbus JOSE를 쓴다
	implementation("org.springframework.boot:spring-boot-starter-security-oauth2-resource-server")
	implementation("org.springframework.boot:spring-boot-starter-validation")
	implementation("org.springframework.boot:spring-boot-starter-webmvc")
	implementation("org.flywaydb:flyway-database-postgresql")
	implementation("org.springframework.modulith:spring-modulith-starter-core")
	implementation("org.springframework.modulith:spring-modulith-starter-jdbc") // ReviewCompleted(HighlightsConfirmed) 기록과 다시 보내기, ADR 0013
	// 사진 업로드 주소 서명(presigner 포함), 업로드 확인(HEAD), 파일 지우기. Spring Boot가 관리하지 않아 공식 SDK를 쓴다
	implementation("software.amazon.awssdk:s3:2.54.0")
	implementation("com.anthropic:anthropic-java:3.3.0") // 해보기 제안 LLM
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
	// OpenAPI 문서 만들기(server/openapi.yaml). 테스트에서만 쓴다: 운영 jar에 문서 주소가 생기지 않게(위험: 노출)
	testImplementation("org.springdoc:springdoc-openapi-starter-webmvc-api:3.2.0")
	// 대표 응답을 문서 스키마(JSON Schema 2020-12)로 검증한다
	testImplementation("com.networknt:json-schema-validator:3.0.9")
	testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

dependencyManagement {
	imports {
		mavenBom("org.springframework.modulith:spring-modulith-bom:${property("springModulithVersion")}")
	}
}

// 컴파일 경고를 모두 켜고 경고 하나라도 있으면 빌드를 실패시킨다.
// serial은 끈다: 예외를 Java 직렬화로 주고받지 않아 serialVersionUID가 쓸모없다.
// try는 끈다: 테스트가 잠금·막기를 try (...)로 쥔 채 시험한다. 본문에서 쓰지 않는 것이 뜻이다
tasks.withType<JavaCompile> {
	options.compilerArgs.addAll(listOf("-Xlint:all,-serial,-try", "-Werror"))
}

spotless {
	java {
		palantirJavaFormat("2.103.0")
		removeUnusedImports()
		trimTrailingWhitespace()
		endWithNewline()
	}
}

tasks.withType<Test> {
	useJUnitPlatform()
	// 설정이 다른 테스트 컨텍스트는 캐시에 남는다. 기본 512MB면 컨텍스트가 늘 때 OutOfMemoryError가 난다
	maxHeapSize = "1g"
}
