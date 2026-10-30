# CLAUDE.md — 책먹자 백엔드

이 파일은 Claude Code가 매 작업 전에 읽는 규칙입니다. 규칙과 실제 코드가 어긋나면 규칙을 고칠지 먼저 물어보세요.

## 프로젝트

책 사진에서 표시한 문장을 뽑아 정리하고, 해보기 제안과 복습으로 잇는 iOS 앱의 백엔드. 포트폴리오 프로젝트라 **"왜 이렇게 설계했는지 설명할 수 있는 코드"**가 목표다. 화려한 추상화보다 읽히는 코드.

## 작업 전에 읽을 것

- 문서 지도: `docs/README.md`. 기능마다 기획·개발 파일이 같은 이름으로 한 쌍이다.
- 기능의 완료 기준과 정책 값(P-): `docs/product/features/<기능>.md`
- 그 기능의 API 계약: `docs/dev/api/<기능>.md`, 공통 규칙·에러 코드·상태 값: `docs/dev/api/conventions.md`
- 데이터 모델: `docs/dev/data-model.md`, 구조와 작업 큐 정책: `docs/dev/architecture.md`, 설계 결정: `docs/dev/decisions/`
- 이벤트 정의: `docs/dev/events.md`
- 작업에 필요한 기능 파일만 읽는다. 아직 정하지 않은 것은 `docs/open-questions.md`.
- 문서끼리 어긋나거나 문서에 없는 결정이 필요하면 **추측하지 말고 멈추고 물어볼 것.** API 계약을 바꾸는 변경은 반드시 먼저 묻는다.
- 화면 용어: 앱에서는 "해보기", 코드·문서에서는 `action`.

## 기술 스택

- Java 21, Spring Boot 3.x, Gradle(Kotlin DSL)
- PostgreSQL 16 + pgvector, Flyway(스키마는 마이그레이션으로만 변경)
- Spring Data JPA (작업 큐처럼 SQL 제어가 필요한 곳은 JdbcTemplate/네이티브 쿼리)
- 객체 저장소: S3 호환(로컬은 MinIO), 업로드는 presigned URL
- 테스트: JUnit 5, AssertJ, Testcontainers(`pgvector/pgvector:pg16`)
- 로컬 인프라: `docker-compose.yml`
- 분석 워커는 `worker/`(Python)에서 별도로. 서버와는 DB 작업 큐로만 통신한다.

## 패키지 구조 (기능별)

```
server/src/main/java/com/chaekmeokja/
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

각 기능 안에서는 `api`(Controller, 요청·응답 DTO) / `application`(Service, 유스케이스) / `domain`(Entity, Repository, 도메인 규칙) / `infra`(외부 연동)로 나눈다. 작은 기능은 억지로 나누지 않아도 된다.

## 코딩 규칙

- 컨트롤러는 DTO만 받고 돌려준다. **엔티티를 API 응답으로 직접 내보내지 않는다.**
- 트랜잭션 경계는 application 서비스에 둔다(`@Transactional`). 컨트롤러·리포지토리에 두지 않는다.
- 에러는 `ErrorCode` enum(API 명세 "에러 코드" 표와 1:1) + `BusinessException` + 전역 핸들러. 응답 형식 `{ code, message, details }`.
- 외부에 노출하는 ID는 `bk_`, `se_`, `ph_` 같은 접두어 + 임의 문자열. DB PK(bigint)는 밖으로 내보내지 않는다(`public_id` 칼럼).
- 시간은 `Instant`(UTC)로 저장·전달. 사용자 시간대가 필요한 것만 `ZoneId`.
- 정책 숫자(사진 50장, 다시 제안 3회 등)는 코드에 박지 말고 `application.yml`의 `chaekmeokja.policies.*`에서 읽는다. `GET /app-config`도 같은 값을 내려준다.
- `Idempotency-Key`가 필요한 엔드포인트는 API 명세에 표시된 것. `IDEMPOTENCY_KEYS` 테이블로 처리한다.
- 엔티티에 `@Data`, `@Setter`를 쓰지 않는다. 상태 변경은 의도가 드러나는 메서드로(`session.end(now)`).
- 새 라이브러리를 추가하기 전에 먼저 물어본다.
- **모듈 경계**: 다른 기능 패키지의 Repository·엔티티·infra를 직접 쓰지 않는다. 그 기능이 공개한 서비스·record·이벤트만 쓰고, 기능을 넘는 참조는 ID로만 둔다. 자세한 규칙: `docs/dev/architecture.md` "모듈 경계".
- **작업 범위**: 프롬프트에 적힌 모듈 밖을 고쳐야 하면 멈추고 묻는다.
- 로그에 문장 본문, 토큰, 이메일 전문을 남기지 않는다.

## 사람이 직접 설계하는 부분 (중요)

아래는 포트폴리오의 핵심이라 **사람이 설계를 정하고, Claude는 계획 승인 없이 구현하지 않는다.** 구현을 요청받으면 먼저 설계 질문과 선택지를 보여 줄 것. 테스트 작성과 리뷰는 적극적으로 돕는다.

- 작업 큐(`FOR UPDATE SKIP LOCKED`, 재시도, 타임아웃) — `job/`
- 멱등성 처리 — `event/` 의 IDEMPOTENCY_KEYS
- 되짚어 보기 완료 트랜잭션(`POST /sessions/{id}/review/complete`)
- 해보기 제안 동시성(세션당 proposed 최대 3개)

## 테스트

- 기능 명세의 **완료 기준이 곧 테스트**다. 테스트 이름이나 `@DisplayName`에 기능 ID를 넣는다. 예: `@DisplayName("SES-01 이미 열린 세션이 있으면 409 SESSION_ALREADY_OPEN")`
- 단위 테스트: 도메인 규칙, 서비스 분기
- 통합 테스트: Testcontainers의 실제 PostgreSQL로. H2를 쓰지 않는다.
- 작업을 끝냈다고 말하기 전에 `./gradlew test`를 돌려 통과를 확인한다.

## 명령어

```bash
docker compose up -d                 # 로컬 PostgreSQL, MinIO
cd server && ./gradlew test          # 전체 테스트
cd server && ./gradlew bootRun       # 로컬 실행
cd server && ./gradlew spotlessApply # 포맷 (도입 후)
```

## 작업 방식

- 큰 작업은 먼저 계획을 보여 주고 승인받은 뒤 구현한다.
- 한 번에 하나의 기능(ID 단위)만. 끝나면 무엇을 바꿨는지, 어떤 테스트로 확인했는지 요약한다.
- 브랜치·커밋·PR 규칙은 `docs/dev/git.md`를 따른다. 커밋 메시지는 한국어, `종류(모듈): 무엇을 (관련 ID)`. 예: `feat(session): 독서 세션 시작 API (SES-01)`
- `main`에 직접 커밋하지 않는다. 작업은 브랜치에서 하고 PR로 올린다.
- 명세와 다르게 구현해야 할 이유가 생기면 구현하지 말고 먼저 알린다. 합의되면 `docs/`도 같이 고친다.
