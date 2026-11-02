# CLAUDE.md — 책먹자

이 파일은 저장소 어디서 일하든 맞는 규칙만 둡니다. 서버·워커·iOS·문서의 규칙은 각 폴더의 `CLAUDE.md`에 있고, 그 폴더의 파일을 다룰 때 함께 읽힙니다. 규칙과 실제 코드가 어긋나면 규칙을 고칠지 먼저 물어보세요.

## 프로젝트

책 사진에서 표시한 문장을 뽑아 정리하고, 해보기 제안과 복습으로 잇는 iOS 독서 앱. 화려한 추상화보다 읽히는 코드를 쓴다.

## 저장소 지도

| 폴더 | 무엇 | 지침 |
| --- | --- | --- |
| `server/` | Spring Boot API (Java 21) | `server/CLAUDE.md` |
| `worker/` | Python 분석 워커 (OCR, 표시 판별, LLM) | `worker/CLAUDE.md` |
| `ios/` | SwiftUI 앱 | `ios/CLAUDE.md` |
| `docs/` | 기획·설계 문서, 디자인 | `docs/CLAUDE.md` |

세 부분은 아래 길로만 이어진다. 다른 부분의 코드를 직접 가져다 쓰지 않는다.

- iOS ↔ 서버: REST API. 계약은 각 작업 폴더 `spec.md`의 설계 절과 `docs/common/conventions.md`.
- 서버 ↔ 워커: PostgreSQL 작업 큐와 테이블. 스키마는 서버의 Flyway 마이그레이션이 소유한다.
- 사진 파일: 앱이 객체 저장소에 직접 올리고(presigned URL), 워커가 읽는다.

## 문서

- 지도는 `docs/README.md`. 동작을 바꾸는 일은 날짜 작업 폴더 `docs/work/<날짜>-<이름>/`의 `intent.md`(왜) → `spec.md`(요구사항과 API 설계) → `plan.md`(층과 증명)로 시작하고, 쌓기만 한다(ADR 0024). 기능 ID의 최신 spec은 `python3 .github/scripts/work-index.py . --id <ID>`로 찾는다.
- 공통 API 규칙·에러 코드·상태 값은 `docs/common/conventions.md`, 화면은 `docs/common/screens.md`, 설계 결정은 `docs/dev/decisions/`, 아직 정하지 않은 것은 `docs/open-questions.md`.
- 작업에 필요한 작업 폴더만 읽는다.
- 우선순위: spec(요구사항과 API 설계) > 데이터 모델 > 나머지.

## 멈추고 물어볼 때

추측해서 진행하지 않는다.

- 문서끼리 어긋나거나, 문서에 없는 결정이 필요할 때
- API 계약을 바꾸는 변경
- 명세와 다르게 구현해야 할 이유가 생겼을 때 (합의되면 `docs/`도 같이 고친다)
- 새 인프라(Redis 같은 별도 서버)가 필요하거나, 코드 모양을 바꾸는 라이브러리(Lombok, MapStruct 같은 것)를 쓰고 싶을 때. 그 밖의 라이브러리는 각 폴더 지침의 기준으로 골라 쓰고 PR에 이유를 적는다
- 요청받은 범위 밖의 모듈·폴더를 고쳐야 할 때
- 큰 작업은 계획을 먼저 보여 주고 승인받는다

## 사람이 직접 설계하는 부분

**사람이 설계를 정하고, Claude는 계획 승인 없이 구현하지 않는다.** 구현을 요청받으면 설계 질문과 선택지를 먼저 보여 준다. 테스트 작성과 리뷰는 적극적으로 돕는다.

- 작업 큐(`FOR UPDATE SKIP LOCKED`, 재시도, 타임아웃)
- 멱등성 처리(`IDEMPOTENCY_KEYS`)
- 되짚어 보기 완료 트랜잭션(`POST /sessions/{id}/review/complete`)
- 해보기 제안 동시성(세션당 proposed 최대 3개)

## 용어

| 화면 | 코드·문서 |
| --- | --- |
| 해보기 | `action` |
| 되짚어 보기 | `review` (S08, REV) |
| 복습, 오늘의 복습 문장 | `reminder` 모듈, `REVIEWS` 테이블 (RVW). 되짚어 보기의 `review`와 헷갈리지 말 것 |
| 연관 있는 문장 | `similar` |
| 문장 | `highlight` |

## 작업 도구

| 할 일 | 쓰는 것 |
| --- | --- |
| 일 시작하기 | `/work <하려는 일>` (intent → spec → plan을 층마다 올리고, 사람이 머지하면 다음 단계) |
| 구현하기 | `/build-stage <작업 폴더>` (plan대로 인수 테스트 층부터 구현 층까지 스택으로, 머지는 사람이, 멈춤 조건에서만 사람을 부름) |
| 설계 결정을 ADR로 남기기 | `/decide` |
| 문서끼리 어긋난 곳 찾기 | `/doc-check` |
| PR 설명 만들기 | `/pr` |
| 변경 리뷰, 위험 라벨 | `reviewer` 에이전트 (읽기 전용, 기준은 `docs/dev/risk.md`) |

## 어디서나 지키는 것

- 로그와 이벤트에 문장 본문, 토큰, 이메일 전문을 남기지 않는다.
- 비밀 값(API 키, `.env`, `.p8`·`.pem`)과 실제 사용자 사진을 커밋하지 않는다. 예시는 `.env.example`에.
- 정책 숫자는 코드에 박지 않는다. 서버는 설정에서 읽고, 앱은 `GET /app-config`로 받는다.
- 시간은 UTC로 저장·전달한다. 사용자 현지 시각이 필요한 것만 시간대를 함께 둔다.

## Git

자세한 규칙은 `docs/dev/git.md`.

- `main`에 직접 커밋하지 않는다. 브랜치에서 작업하고 PR로 올린다.
- 커밋 메시지는 한국어, `종류(모듈): 무엇을 (관련 ID)`. 예: `feat(session): 독서 세션 시작 API (SES-01)`
- 기획·API는 작업 폴더의 spec 층에서 먼저 바꾸고 머지한 뒤, 그 위에 코드를 쌓는다(`docs/work/README.md`).
- PR은 스택(`gh stack`)으로 작게 쌓는다. 사람은 관문 PR과 위험 라벨(`docs/dev/risk.md`)이 붙은 층만 보고, 머지는 사람이 한다. 구현 전에 사람이 `plan.md` 증명 표를 승인하고, AI가 그 표를 옮긴 인수 테스트는 구현이 바꾸지 않는다(`docs/dev/git.md` "리뷰와 머지").

## 끝내기 전에

- 한 번에 기능 하나(ID 단위)만 한다.
- 고친 폴더의 지침에 적힌 테스트를 돌려 통과를 확인한다. 돌리지 못했으면 못 돌렸다고 말한다.
- 무엇을 바꿨는지, 어떤 테스트로 확인했는지 요약한다.
