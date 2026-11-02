# server/CLAUDE.md — Spring Boot API

루트 `CLAUDE.md`에 더해, `server/`에서 일할 때 지키는 규칙입니다.

## 기술 스택

- Java 21, Spring Boot 4.1.x, Gradle(Kotlin DSL) ([ADR 0009](../docs/dev/decisions/0009-spring-boot-4.md))
- PostgreSQL 16 + pgvector, Flyway
- Spring Data JPA. 작업 큐처럼 SQL을 직접 다뤄야 하는 곳은 JdbcTemplate이나 네이티브 쿼리
- 객체 저장소: S3 호환(로컬은 SeaweedFS, [ADR 0018](../docs/dev/decisions/0018-local-s3-seaweedfs.md)), 업로드는 presigned URL
- 테스트: JUnit, AssertJ, Testcontainers(`pgvector/pgvector:pg16`)
- 모듈 경계 검사: Spring Modulith 2.1.x, ArchUnit ([ADR 0008](../docs/dev/decisions/0008-module-boundary-check.md))

## 라이브러리 고르기

사람에게 묻지 않고 아래 기준으로 고르고, PR "왜 이렇게, 다른 선택지"에 이름·버전·이유·비교한 대안을 적는다. 기준을 모두 만족하지 못하면 멈추고 묻는다.

1. Spring Boot가 버전을 관리하는 공식 starter·모듈이 있으면 그것을 쓴다.
2. 없으면 그 서비스의 공식 SDK(예: AWS SDK, Anthropic Java SDK)를 쓴다.
3. 그것도 없으면 널리 쓰이고 최근 1년 안에 릴리스가 있는 라이브러리. 라이선스는 Apache 2.0·MIT·BSD.
4. 이미 같은 일을 하는 의존성이 있으면 새로 더하지 않는다.
5. JDK와 Spring으로 짧게 할 수 있으면 라이브러리를 더하지 않는다.

**묻고 나서 쓰는 것**: 새 인프라가 필요한 것(Redis, 메시지 큐 등), 코드 모양을 바꾸는 것(Lombok, MapStruct, QueryDSL 같은 코드 생성·어노테이션 처리기), 유료·상용, 이미 정한 라이브러리를 바꾸는 것.

## Spring Boot 4 주의

예제와 습관이 Boot 3 기준인 경우가 많다. 아래는 Boot 4 방식으로 쓴다.

- 목 빈은 `@MockitoBean`·`@MockitoSpyBean`. `@MockBean`·`@SpyBean`은 없다.
- starter는 기술별: 웹은 `spring-boot-starter-webmvc`, Flyway는 `spring-boot-starter-flyway`를 따로. 테스트도 기술별 `-test` starter.
- `@SpringBootTest`만으로는 MockMvc가 설정되지 않는다. `@AutoConfigureMockMvc`를 붙인다.
- Jackson은 3이다. 패키지는 `tools.jackson`(어노테이션만 `com.fasterxml.jackson.annotation` 그대로). 매퍼를 바꾸려면 `JsonMapper` 빈을 둔다.
- Testcontainers는 2다. 모듈 이름은 `org.testcontainers:testcontainers-postgresql`, 컨테이너 클래스는 `org.testcontainers.postgresql.PostgreSQLContainer`를 쓴다.
- 확실하지 않은 API는 Boot 4 문서나 빌드로 확인하고 쓴다.

## 명령어

```bash
docker compose up -d        # 저장소 루트에서. 로컬 PostgreSQL, S3(SeaweedFS)
./gradlew test              # 전체 테스트 (Docker 필요). @Tag("pending") 인수 테스트는 뺀다
./gradlew test -PincludePending   # pending 인수 테스트만. 구현 전에는 모두 실패해야 한다
./gradlew bootRun           # 로컬 실행. API는 /v1 아래(예: /v1/app-config)
```

## 패키지 구조 (기능별)

아래는 목표 구조다. 패키지는 그 기능을 작업할 때 만든다.

```
src/main/java/com/chaekmeokja/
├── common/        에러 코드, 전역 예외 처리, 공통 응답, 시간, ID 생성, 설정(policies)
├── auth/          소셜 로그인, JWT, 리프레시 토큰, 계정 연결
├── user/          내 정보, 설정, 기기(푸시 토큰), 계정 삭제
├── book/          서재, 책
├── session/       독서 세션
├── photo/         사진 등록, 업로드 URL, 업로드 완료
├── job/           분석 작업 큐 (JobQueue 인터페이스 + DB 구현)
├── review/        되짚어 보기 조회·임시 저장·완료
├── highlight/     내 문장, 검색, 비슷한 문장
├── action/        해보기 제안·저장·목록
├── reminder/      오늘의 복습, 푸시 발송
└── event/         클라이언트 이벤트 수집, 멱등성 키
```

각 기능 안은 `api`(Controller, 요청·응답 DTO) / `application`(Service, 유스케이스) / `domain`(Entity, Repository, 도메인 규칙) / `infra`(외부 연동)로 나눈다. 작은 기능은 억지로 나누지 않아도 된다.

## 모듈 경계

자세한 규칙은 `docs/common/architecture.md` "모듈 경계". **테스트가 막는다**: `ModularityTest`(Spring Modulith `verify()`)와 `ArchitectureRulesTest`(ArchUnit)가 `./gradlew test`에서 돈다. 실패하면 규칙을 우회하지 말고 설계를 고친다. 규칙이 맞지 않는다고 생각되면 멈추고 묻는다.

- 다른 기능 패키지의 Repository·엔티티·`infra`를 직접 쓰지 않는다. 그 기능이 공개한 서비스·record·이벤트만 쓴다.
- 다른 모듈에 공개할 인터페이스·record는 **모듈 최상위 패키지**에 둔다. 하위 패키지(`api`, `application`, `domain`, `infra`)는 내부다. 예외는 `common` 하나로, 열린 모듈(`@ApplicationModule(type = Type.OPEN)`)이라 하위 패키지까지 누구나 쓴다. 대신 `common`이 다른 기능 모듈을 참조하면 ArchUnit 규칙이 막는다.
- 모듈 하나의 테스트는 가능하면 `@ApplicationModuleTest`로 그 모듈만 띄운다. 다른 모듈은 공개 인터페이스를 `@MockitoBean`으로 대신한다.
- 기능을 넘는 참조는 ID 값으로만 둔다. 모듈을 넘는 JPA 연관관계를 만들지 않는다.
- 후속 처리는 이벤트로 잇는다(예: 되짚어 보기 완료 → 해보기·복습).
- `common`은 누구나 쓰고, `common`은 다른 모듈을 모른다. 순환 참조를 만들지 않는다.

## 코딩 규칙

- 컨트롤러 경로에는 `/v1`을 쓰지 않는다. `common.web.ApiPathConfig`가 `@RestController`에 붙인다(actuator는 `/actuator` 그대로).
- 컨트롤러는 DTO만 받고 돌려준다. **엔티티를 API 응답으로 직접 내보내지 않는다.**
- 트랜잭션 경계는 application 서비스에 둔다(`@Transactional`). 컨트롤러·리포지토리에 두지 않는다.
- 에러는 `ErrorCode` enum(`conventions.md` "에러 코드" 표와 1:1) + `BusinessException` + 전역 핸들러. 응답은 `{ code, message, details }`.
- 외부에 노출하는 ID는 `bk_`, `se_`, `ph_` 같은 접두어 + 임의 문자열(`public_id` 칼럼). DB PK(bigint)는 밖으로 내보내지 않는다.
- 시간은 `Instant`(UTC). 사용자 시간대가 필요한 것만 `ZoneId`. 현재 시각은 주입한 `Clock`에서 얻는다.
- 정책 숫자(사진 50장, 다시 제안 3회 등)는 `application.yml`의 `chaekmeokja.policies.*`에서 읽는다. `GET /app-config`도 같은 값을 내려준다.
- `Idempotency-Key`는 API 명세에 표시된 엔드포인트에만. `IDEMPOTENCY_KEYS` 장부로 처리하고, 사진 등록만 `page_images.idempotency_key`로 같은 사진을 찾아 새 업로드 주소를 준다([ADR 0010](../docs/dev/decisions/0010-idempotency.md)).
- 엔티티에 `@Data`, `@Setter`를 쓰지 않는다. 상태 변경은 의도가 드러나는 메서드로(`session.end(now)`).

## 데이터베이스

- 스키마는 Flyway 마이그레이션으로만 바꾼다. 테이블 설계는 `docs/common/data-model.md`.
- **`main`에 들어간 마이그레이션 파일은 고치지 않는다.** 바꿀 게 있으면 새 버전 파일을 만든다.
- 워커도 이 스키마를 쓴다. 워커가 읽고 쓰는 테이블·칼럼을 바꾸면 워커 쪽 영향을 PR에 적는다.

## 테스트

- 기능 명세의 **완료 기준이 곧 테스트**다. 테스트 이름이나 `@DisplayName`에 기능 ID를 넣는다.
  예: `@DisplayName("SES-01 이미 열린 세션이 있으면 409 SESSION_ALREADY_OPEN")`
- **인수 테스트**(`src/test/java/com/chaekmeokja/acceptance/<기능>/`): 사람이 승인한 증명 표를 옮긴 명세. HTTP 요청·응답 수준이고 구현 클래스를 import하지 않는다. 구현 PR은 `@Tag("pending")`만 떼고 내용은 바꾸지 않는다(`docs/dev/git.md` "리뷰와 머지"). 사람이 승인한 증명 표는 작업 폴더의 `plan.md`에 있다(`/build-stage`의 tests 층이 옮긴다). 폴더(패키지) 이름은 기능 이름에서 `-`를 뺀 것이다(`session-capture` → `sessioncapture`). 바탕 클래스와 단언 도우미는 `acceptance/support/`(`AcceptanceTest`, `ApiAssertions.expectError`).
- 단위 테스트: 도메인 규칙, 서비스 분기
- 통합 테스트: Testcontainers의 실제 PostgreSQL로. H2를 쓰지 않는다.
- 동시성 규칙(세션 1개, 제안 3개 등)은 스레드를 여러 개 띄운 테스트로 확인한다.
- 끝내기 전에 `./gradlew test`. Docker가 없는 환경이라 돌리지 못했으면 그렇다고 말한다.
