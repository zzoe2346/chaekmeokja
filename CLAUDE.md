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
| `ops/` | 운영 Compose와 `.env.example` | `docs/dev/ops.md` |

세 부분은 아래 길로만 이어진다. 다른 부분의 코드를 직접 가져다 쓰지 않는다.

- iOS ↔ 서버: REST API. 계약은 각 작업 폴더 `spec.md`의 설계 절과 `docs/common/conventions.md`.
- 서버 ↔ 워커: PostgreSQL 작업 큐와 테이블. 스키마는 서버의 Flyway 마이그레이션이 소유한다.
- 사진 파일: 앱이 객체 저장소에 직접 올리고(presigned URL), 워커가 읽는다.

## 문서

- 지도는 `docs/README.md`.
- 일은 Linear 이슈(팀 SEO)에서 시작한다. 이슈 본문(Why·Change·Done when·Not doing·Agent notes)이 intent다. `/issue`로 쓰고, iOS 화면은 `/try SEO-n`으로 먼저 고른다. 사람이 Todo로 옮기면 `/work SEO-n`이 PR 하나로 만든다. 사람이 고친 것은 `/rule-to-check`로 검사로 옮긴다.
- 옛 흐름(`/design` → `/slice` → `/build` → `/ship`, `/queue`, `docs/work/`)은 개편 5단계까지 남는다. 이미 있는 작업 폴더만 그 흐름으로 마친다(`docs/work/README.md`).
- 공통 API 규칙·에러 코드·상태 값은 `docs/common/conventions.md`, 화면은 `docs/common/screens.md`, 설계 결정은 `docs/dev/decisions/`, 위험한 곳은 `docs/dev/risk.md`, 아직 정하지 않은 것은 `docs/open-questions.md`.
- 작업에 필요한 작업 폴더만 읽는다.

## 멈추고 물어볼 때

사람과 대화하며 일할 때는 추측해서 진행하지 않고 아래에서 묻는다. 작업 폴더 흐름에서는 묻지 않고, 정한 것을 spec이나 `report.md`에 적고 이어 간다(`docs/work/README.md`). 예외로 `/design`은 intent와 위험 결정(새 인프라, 유료·상용, 새 외부 서비스 포함)을 사람과 정한다.

- 문서끼리 어긋나거나, 문서에 없는 결정이 필요할 때
- API 계약을 바꾸는 변경
- 명세와 다르게 구현해야 할 이유가 생겼을 때 (합의되면 `docs/`도 같이 고친다)
- 새 인프라(Redis 같은 별도 서버)가 필요하거나, 코드 모양을 바꾸는 라이브러리(Lombok, MapStruct 같은 것)를 쓰고 싶을 때. 그 밖의 라이브러리는 각 폴더 지침의 기준으로 골라 쓰고 PR에 이유를 적는다
- 요청받은 범위 밖의 모듈·폴더를 고쳐야 할 때

## 용어

| 화면 | 코드·문서 |
| --- | --- |
| 해보기 | `action` |
| 되짚어 보기 | `review` (S08, REV) |
| 복습, 오늘의 복습 문장 | `reminder` 모듈, `REVIEWS` 테이블 (RVW). 되짚어 보기의 `review`와 헷갈리지 말 것 |
| 연관 있는 문장 | `similar` |
| 문장 | `highlight` |

## 어디서나 지키는 것

- 로그와 이벤트에 문장 본문, 토큰, 이메일 전문을 남기지 않는다.
- 비밀 값(API 키, `.env`, `.p8`·`.pem`)과 실제 사용자 사진을 커밋하지 않는다. 예시는 `.env.example`에. 예외: `worker/tests/fixtures/marks/`의 시험 사진(저장소 주인이 찍은 것, WRK-10).
- 정책 숫자는 코드에 박지 않는다. 서버는 설정에서 읽고, 앱은 `GET /app-config`로 받는다.
- 시간은 UTC로 저장·전달한다. 사용자 현지 시각이 필요한 것만 시간대를 함께 둔다.

## Git

자세한 규칙은 `docs/dev/git.md`.

- `main`에 직접 커밋하지 않는다. 브랜치에서 작업하고 PR로 올린다. 작업 폴더의 스택은 `/ship`이 검사를 통과하면 머지하고, 그 밖의 PR은 `pr-check`가 판정하고 그것이나 사람이 웹에서 머지한다. 에이전트는 머지하지 않는다(`docs/dev/git.md` "머지").
- 커밋 메시지와 PR 제목은 한국어, `종류: 무엇을 (SEO-번호)`. 종류는 `feat` `fix` `docs` `chore` `refactor` `test`. 괄호 모듈(scope)은 쓰지 않는다. 이슈가 없으면 번호를 뺀다. 예: `feat: 독서 세션 시작 API (SEO-140)`

## 끝내기 전에

- 고친 폴더의 지침에 적힌 테스트를 돌려 통과를 확인한다. 돌리지 못했으면 못 돌렸다고 말한다.
- 무엇을 바꿨는지, 어떤 테스트로 확인했는지 요약한다.
