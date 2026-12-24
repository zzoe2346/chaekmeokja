---
paths:
  - "server/**"
---

# 서버 (Spring Boot API)

루트 `CLAUDE.md`에 더해, `server/`에서 일할 때 지키는 규칙이다. 테스트는 `server-tests.md`, 마이그레이션은 `migrations.md`, 위험 신호는 `risk.md`.

## 라이브러리 고르기

아래 기준으로 고르고, PR `Why`에 이름·버전·이유·비교한 대안을 적는다. 기준을 모두 만족하지 못하면 멈추고 묻는다.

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
./gradlew test              # 전체 테스트 (Docker 필요)
./gradlew bootRun           # 로컬 실행. API는 /v1 아래(예: /v1/app-config)
./gradlew spotlessApply     # 코드 모양 고치기(palantir-java-format). CI는 spotlessCheck로 본다
```

- **코드 모양**: 들여쓰기·줄 바꿈은 손으로 맞추지 않는다. 커밋 전에 `./gradlew spotlessApply`를 돌린다. 들여쓰기는 공백 4칸이다(텍스트 블록 안은 그대로 둔다).
- **컴파일 경고**: `-Xlint:all -Werror`라 경고 하나도 빌드 실패다(`serial`·`try`만 끔, `build.gradle.kts`). 라이브러리 탓에 피할 수 없는 경고만 가장 좁은 곳에 `@SuppressWarnings`를 붙이고 이유를 주석으로 적는다.

- 끝내기 전에 `./gradlew test`. Docker가 없는 환경이라 돌리지 못했으면 그렇다고 말한다.
- 같은 Gradle 프로젝트에서 테스트를 겹쳐 돌리지 않는다. 결과 파일과 `build/classes`가 서로 지워져, 테스트 실패가 아닌 빌드 실패(`NoSuchFileException`)가 난다. 서브에이전트도 같다.

- **OpenAPI 문서**: `server/openapi.yaml`은 서버 코드로 만든다. 손으로 고치지 않는다. API(컨트롤러, 요청·응답 record)를 바꿨으면 같은 PR에서 다시 만든다. 다르면 `OpenApiExportTest`가 실패한다.

  ```bash
  OPENAPI_WRITE=true ./gradlew test --tests '*OpenApiExportTest' --rerun
  ```

  - 만들기 설정은 `src/test/java/.../common/openapi/OpenApiConfig`와 `application.yml`의 `springdoc`. springdoc은 테스트 classpath에만 있다(운영에 문서 주소 없음).
  - 응답 record의 칸은 모두 필수다. `null`이 될 수 있는 칸은 `org.jspecify.annotations.Nullable`을 붙인다(문서에서 `type: [<타입>, "null"]`). `@JsonInclude(NON_NULL)` 안의 `@Nullable` 칸은 필수가 아니다.
  - 응답에 필수 칸을 더하면 iOS 테스트가 깨진다. openapi `required`가 늘어, 그 칸 없는 가짜 본문을 생성 클라이언트로 읽는 머지된 iOS 테스트가 디코딩에서 실패한다. 새 칸을 `@JsonInclude(NON_NULL)` + `@Nullable`로 두거나 가짜 본문을 준비 고침으로 채운다.

## 패키지 구조 (기능별)

아래는 목표 구조다. 패키지는 그 기능을 작업할 때 만든다.

```
src/main/java/com/chaekmeokja/
├── common/        에러 코드, 전역 예외 처리, 공통 응답, 시간, ID 생성, 설정(policies)
├── auth/          소셜 로그인, JWT, 리프레시 토큰, 계정 연결
├── user/          내 정보, 설정, 기기(푸시 토큰), 계정 삭제
├── book/          책
├── library/       서재 홈·책 상세 모으기(GET /library, GET·PATCH /books/{id}, 표 없음)
├── session/       독서 세션
├── photo/         사진 등록, 업로드 URL, 업로드 완료
├── job/           분석 작업 큐 (JobQueue 인터페이스 + DB 구현)
├── review/        되짚어 보기 조회·임시 저장·완료
├── highlight/     내 문장, 검색, 비슷한 문장
├── reminder/      오늘의 복습, 푸시 발송
├── stats/         기록 탭의 달별 통계(표 없음)
├── sample/        온보딩 예시 책
└── event/         멱등성 키 장부
```

각 기능 안은 `api`(Controller, 요청·응답 DTO) / `application`(Service, 유스케이스) / `domain`(Entity, Repository, 도메인 규칙) / `infra`(외부 연동)로 나눈다. 작은 기능은 억지로 나누지 않아도 된다.

## 모듈 경계

목표: 기능 하나를 바꿔도 다른 기능이 깨지지 않게 한다. **테스트가 막는다**: 모듈 사이는 `ModularityTest`(Spring Modulith `verify()`), 모듈 안쪽은 `ArchitectureRulesTest`(ArchUnit)가 `./gradlew test`에서 돈다(ADR 0008). 실패하면 규칙을 우회하지 말고 설계를 고친다. 규칙이 맞지 않는다고 생각되면 멈추고 묻는다.

"모듈"은 위 기능 패키지 하나(book, session, photo, review, highlight ...)다.

- **자기 모듈 안에서는** JPA, Repository, 엔티티를 평소처럼 쓴다. 같은 모듈 안의 `@ManyToOne` 같은 연관관계도 괜찮다.
- **다른 모듈은 그 모듈이 공개한 것만 쓴다.** 공개 서비스(인터페이스)와 결과 record(DTO), 이벤트. 다른 모듈의 Repository, 엔티티, `infra`를 가져다 쓰지 않는다. 공개할 타입은 **모듈 최상위 패키지**에 둔다(예: `com.chaekmeokja.highlight.HighlightQuery`, `com.chaekmeokja.review.ReviewCompleted`). 하위 패키지(`api`, `application`, `domain`, `infra`)는 모듈 내부다.
- **모듈을 넘는 참조는 ID 값으로만** 둔다(`Long sessionId`). 모듈을 넘는 JPA 연관관계는 만들지 않는다.
- **후속 처리는 이벤트로** 잇는다. 예: photo가 "사진이 바뀜"(`PhotoReplaced`)을 발행하면 review가 받아 그 사진의 문장과 임시 저장을 지운다. photo는 review를 모른다.
- `common`은 누구나 쓸 수 있고, `common`은 다른 모듈을 모른다. `common`만 열린 모듈(`@ApplicationModule(type = Type.OPEN)`)이라 하위 패키지까지 공개된다. 대신 `common`이 다른 기능 모듈을 참조하면 ArchUnit 규칙이 막는다.
- 순환 참조를 만들지 않는다.

## 코딩 규칙

- `ArchitectureRulesTest`가 막는 것: 컨트롤러 경로의 `/v1`(`common.web.ApiPathConfig`가 붙인다), API 응답 속 엔티티(DTO로 옮긴다), application 밖 `@Transactional`, `Instant.now()`·`Clock.systemUTC()` 직접 호출(주입한 `Clock`을 쓴다), 엔티티 public setter. 실패 메시지가 고치는 법을 말한다.
- 에러는 `ErrorCode` enum + `BusinessException` + 전역 핸들러. 코드마다 언제 쓰는지와 앱이 할 일은 `ErrorCode`의 상수 주석.
- 시간은 코드에서 `Instant`(UTC). 사용자 시간대가 필요한 것만 `ZoneId`.
- 정책 숫자(사진 50장, 메모 글자 수 등)는 `application.yml`의 `chaekmeokja.policies.*`에서 읽는다. `GET /app-config`도 같은 값을 내려준다.
- `Idempotency-Key`는 API 명세에 표시된 엔드포인트에만. `IDEMPOTENCY_KEYS` 장부로 처리하고, 사진 등록만 `page_images.idempotency_key`로 같은 사진을 찾아 새 업로드 주소를 준다(ADR 0010).
- 엔티티에 `@Data`, `@Setter`를 쓰지 않는다. 상태 변경은 의도가 드러나는 메서드로(`session.end(now)`).

## API 규칙

계약은 서버가 만드는 `server/openapi.yaml`과 `ErrorCode`. 아래는 모든 엔드포인트가 같이 따르는 것.

| 항목 | 규칙 |
| --- | --- |
| 인증 | `Authorization: Bearer <access token>`. 인증이 필요 없는 건 게스트 시작·로그인·갱신·`GET /app-config`뿐(컨트롤러의 `@PublicApi`) |
| 성공 응답 | 리소스를 그대로 담는다(감싸는 `data` 없음). 목록은 `{ "items": [...], "nextCursor": "..." }` |
| 에러 응답 | HTTP 상태 + `{ code, message, details }`. `message`는 화면에 바로 띄울 문장, 앱의 분기는 `code`로 |
| 페이지네이션 | 커서 방식 `?cursor=&limit=`. 마지막 페이지면 `nextCursor: null`. `limit`이 숫자가 아니거나 범위 밖이면 `422 VALIDATION_FAILED`(맞추어 주지 않는다), 받은 적 없는 `cursor`는 `400 BAD_REQUEST`. 커서는 불투명 문자열이고 내부 bigint를 넣지 않는다(`common.pagination`) |
| 멱등성 | `Idempotency-Key`(클라이언트 UUID)를 받는 엔드포인트는 같은 사용자·엔드포인트·키로 다시 오면 첫 응답을 그대로 돌려준다. 처리 중이면 `409 IDEMPOTENCY_IN_PROGRESS`, 같은 키에 다른 본문이면 `422 IDEMPOTENCY_KEY_REUSED`(ADR 0010) |
| ID | 외부 ID는 문자열(`bk_`, `se_`, `ph_` 같은 종류 접두어 + 임의값, `public_id` 칼럼). DB PK(bigint)는 밖으로 내보내지 않는다 |
| 시간 | ISO 8601 UTC(`2026-10-24T01:14:00Z`). 사용자 현지 시각이 필요한 것만 `"21:00"` + `timeZone` |
| 부분 수정 | `PATCH`는 보낸 필드만 바꾼다 |
| 남의 리소스 | 다른 사용자의 리소스는 `404 NOT_FOUND`(있는지 알리지 않는다). `403`을 쓰지 않는다 |

## 데이터베이스

- 스키마는 Flyway 마이그레이션으로만 바꾼다. 테이블 설계의 기준도 마이그레이션이다.
- 마이그레이션 파일 규칙은 `migrations.md`(마이그레이션 폴더를 다룰 때 읽힌다).
- 워커도 이 스키마를 쓴다. 워커가 읽고 쓰는 테이블·칼럼을 바꾸면 워커 쪽 영향을 PR에 적는다.
