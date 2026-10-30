# 1. 프로젝트 뼈대

CLAUDE.md와 docs/README.md를 먼저 읽고, 아래를 만드는 **계획부터** 보여 줘. 내가 승인하면 구현해.

## 만들 것

1. `server/`에 Spring Boot 3.x 프로젝트 (Java 21, Gradle Kotlin DSL)
   - 의존성: web, validation, data-jpa, postgresql, flyway, actuator, security(지금은 전부 허용), testcontainers(postgresql), junit5, assertj
   - 패키지 루트 `com.chaekmeokja`, CLAUDE.md의 기능별 패키지 중 `common`만 실제로 만든다
2. 루트에 `docker-compose.yml`: `pgvector/pgvector:pg16`, MinIO. `.env.example` 포함
3. Flyway `V1__init.sql`: `CREATE EXTENSION IF NOT EXISTS vector;`와 `users` 테이블만. 나머지 테이블은 각 기능 작업 때 추가한다
4. `common` 모듈
   - `ErrorCode` enum: docs/dev/api/conventions.md의 "에러 코드" 표 전체를 옮긴다(HTTP 상태, code, 기본 message)
   - `BusinessException`, 전역 예외 처리기 → `{ code, message, details }` 응답, `X-Request-Id` 헤더
   - 공개 ID 생성기(접두어 + 임의 문자열)
   - `chaekmeokja.policies.*` 설정 바인딩(`@ConfigurationProperties`): 문서 "GET /app-config"의 policies 값 전부
5. `GET /app-config` 엔드포인트(인증 없음) — 설정 값을 그대로 내려준다
6. 테스트
   - Testcontainers로 컨텍스트가 뜨고 Flyway가 적용되는 통합 테스트
   - 없는 경로 → 404 `NOT_FOUND` 형식 확인
   - `/app-config`가 정책 값을 돌려주는지

7. `.github/workflows/server-ci.yml`: PR과 `main` 푸시에서 `server/` 변경이 있으면 JDK 21로 `./gradlew test`를 돌린다(Testcontainers가 GitHub Actions의 Docker로 동작하는지 확인)

## 작업 방식

- 브랜치 `chore/01-skeleton`에서 작업하고, 커밋·PR은 `docs/dev/git.md` 규칙을 따른다(한국어 커밋 메시지).

## 완료 조건

- `docker compose up -d` 후 `./gradlew test` 통과
- README의 로컬 실행 방법이 실제로 동작
- PR에서 CI가 초록색

새 라이브러리(예: Lombok, MapStruct)를 쓰고 싶으면 이유와 함께 먼저 물어봐.
