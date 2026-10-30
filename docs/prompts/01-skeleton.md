# 1. 프로젝트 뼈대

CLAUDE.md와 docs/README.md를 먼저 읽고, 아래를 만드는 **계획부터** 보여 줘. 내가 승인하면 구현해.

## 만들 것

1. `server/`에 Spring Boot 4.1.x 프로젝트 (Java 21, Gradle Kotlin DSL, ADR 0009). 시작 전에 4.1 릴리스 노트를 확인하고, `server/CLAUDE.md` "Spring Boot 4 주의"를 따른다
   - 의존성: webmvc, validation, data-jpa, postgresql, flyway, actuator, security(지금은 전부 허용), testcontainers-postgresql(Testcontainers 2), junit, assertj (Boot 4의 기술별 starter 이름으로)
   - 모듈 경계 검사(ADR 0008): Spring Modulith 2.1.x(core, test, docs), ArchUnit
   - 패키지 루트 `com.chaekmeokja`, CLAUDE.md의 기능별 패키지 중 `common`만 실제로 만든다
2. 루트에 `docker-compose.yml`: `pgvector/pgvector:pg16`, MinIO. `.env.example` 포함
3. Flyway `V1__init.sql`: `CREATE EXTENSION IF NOT EXISTS vector;`와 `users` 테이블만. 나머지 테이블은 각 기능 작업 때 추가한다
4. `common` 모듈
   - `ErrorCode` enum: docs/dev/api/conventions.md의 "에러 코드" 표 전체를 옮긴다(HTTP 상태, code, 기본 message)
   - `BusinessException`, 전역 예외 처리기 → `{ code, message, details }` 응답, `X-Request-Id` 헤더
   - 공개 ID 생성기(접두어 + 임의 문자열)
   - `chaekmeokja.policies.*` 설정 바인딩(`@ConfigurationProperties`): 문서 "GET /app-config"의 policies 값 전부
5. `GET /app-config` 엔드포인트(인증 없음) — 설정 값을 그대로 내려준다
6. 모듈 경계 검사 (ADR 0008)
   - `common/package-info.java`에 `@ApplicationModule(type = Type.OPEN)` (공용 모듈이라 하위 패키지까지 공개)
   - `ModularityTest`: `ApplicationModules.of(...).verify()`와 `Documenter`로 모듈 관계도 생성
   - `ArchitectureRulesTest`: domain은 infra를 모른다, api는 Repository를 직접 쓰지 않는다, 엔티티에 public setter 없음, `common`은 다른 기능 모듈을 참조하지 않는다
   - 둘 다 `./gradlew test`에 포함
7. 테스트
   - Testcontainers로 컨텍스트가 뜨고 Flyway가 적용되는 통합 테스트
   - 없는 경로 → 404 `NOT_FOUND` 형식 확인
   - `/app-config`가 정책 값을 돌려주는지

8. `.github/workflows/server-ci.yml`: PR과 `main` 푸시에서 `server/` 변경이 있으면 JDK 21로 `./gradlew test`를 돌린다(Testcontainers가 GitHub Actions의 Docker로 동작하는지 확인)
   - 기본 `./gradlew test`는 `@Tag("pending")`을 뺀다. pending만 돌리는 방법(예: `-PincludePending`)도 둔다
   - "인수 테스트 불변" 검사: PR에서 `src/test/java/com/chaekmeokja/acceptance/` 아래 변경이 `@Tag("pending")` 삭제뿐인지 확인하고, 아니면 실패. PR에 `tests-approved` 라벨이 있으면 통과
9. 인수 테스트 지원 코드 `acceptance/support/`: Testcontainers DB로 서버를 띄우고, 테스트 사용자로 HTTP 요청을 보내는 짧은 도우미. 인증이 없는 지금은 틀만 둔다
10. 머지 뒤 GitHub 설정(사람이 함): `main` 브랜치 보호, 필수 검사(테스트, 인수 테스트 불변), "Allow auto-merge", "Automatically delete head branches"

## 작업 방식

- 브랜치 `chore/01-skeleton`에서 작업하고, 커밋·PR은 `docs/dev/git.md` 규칙을 따른다(한국어 커밋 메시지).

## 완료 조건

- `docker compose up -d` 후 `./gradlew test` 통과
- README의 로컬 실행 방법이 실제로 동작
- PR에서 CI가 초록색

새 라이브러리(예: Lombok, MapStruct)를 쓰고 싶으면 이유와 함께 먼저 물어봐.
