# 0009. Spring Boot 4.1로 시작한다

- 상태: 채택
- 날짜: 2026-10-30

## 맥락

서버 뼈대를 만들기 전에 Spring Boot 주 버전을 정해야 했다. `server/CLAUDE.md`와 뼈대 단계 작업 목록에는 "Spring Boot 3.x"로 적혀 있었다. 2026-10 기준 Maven Central의 최신은 3.5.16과 4.1.2다. Spring Modulith도 Boot 버전에 맞춰 고른다(1.4.x는 Boot 3.5, 2.0.x는 Boot 4.0, 2.1.x는 Boot 4.1 기준).

## 결정

Spring Boot 4.1.x와 Spring Modulith 2.1.x로 시작한다.

## 근거

- 새 프로젝트라 옮길 코드가 없어 3→4 마이그레이션 비용이 없다. 3.5로 시작하면 나중에 4로 올리는 작업이 따로 생긴다.
- 4.x는 Spring Framework 7, Jakarta EE 11, Hibernate 7, Testcontainers 2, Jackson 3 기반이고, 재시도 기능 내장, API 버전 관리 자동 설정 같은 새 기능을 쓸 수 있다.
- 대안 3.5는 참고 자료(블로그·강의·질문 답변)가 대부분 Boot 3 기준이라 배우기 편하다. 최신 기반을 고르는 쪽을 택했다.

## 대가와 재검토 조건

- 인터넷 예제와 AI가 짜는 코드가 Boot 3 습관으로 나올 수 있다(`@MockBean`, `spring-boot-starter-web`, `com.fasterxml.jackson`). `.claude/rules/server.md` "Spring Boot 4 주의"에 적고, 빌드·테스트로 거른다.
- 뼈대 단계를 시작할 때 4.1 릴리스 노트를 확인한다(이 결정은 4.0 릴리스 노트와 마이그레이션 가이드를 읽고 내렸다).
- 근거 자료: [Spring Boot 4.0 Release Notes](https://github.com/spring-projects/spring-boot/wiki/Spring-Boot-4.0-Release-Notes), [Spring Boot 4.0 Migration Guide](https://github.com/spring-projects/spring-boot/wiki/Spring-Boot-4.0-Migration-Guide).
