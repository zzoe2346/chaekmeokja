# CLAUDE.md — 책먹자

이 파일은 저장소 어디서 일하든 맞는 규칙만 둡니다. 서버·워커·iOS·문서·운영의 규칙은 `.claude/rules/`에 있고, `paths:`에 맞는 파일을 다룰 때 함께 읽힙니다. 규칙과 실제 코드가 어긋나면 규칙을 고칠지 먼저 물어보세요.

## 프로젝트

책 사진에서 표시한 문장을 뽑아 모으고, 복습으로 다시 꺼내 보는 iOS 독서 앱. 화려한 추상화보다 읽히는 코드를 쓴다.

## 저장소 지도

| 폴더 | 무엇 | 규칙 (`.claude/rules/`) |
| --- | --- | --- |
| `server/` | Spring Boot API (Java 21) | `server.md`, `server-tests.md`, `migrations.md`, `risk.md` |
| `worker/` | Python 분석 워커 (OCR, 표시 판별, LLM) | `worker.md`, `worker-tests.md`, `risk.md` |
| `ios/` | SwiftUI 앱 | `ios.md`, `ios-tests.md` |
| `docs/` | 설계 결정(ADR) | `docs.md` |
| `site/` | 처리방침·약관·지원 정적 HTML(Vercel, chaekmeokja.jeongseonghun.com) | `docs.md` |
| `ops/` | 운영 Compose와 절차(`ops/README.md`) | `ops.md` |
| `scripts/`, `.claude/`, `.github/` | 판정 스크립트, 훅·스킬·에이전트, CI | `checks.md` |

테스트 공통 규칙은 `tests.md`.

세 부분은 아래 길로만 이어진다. 다른 부분의 코드를 직접 가져다 쓰지 않는다.

- iOS ↔ 서버: REST API. 계약은 서버가 만드는 `server/openapi.yaml`과 `ErrorCode.java`(에러 코드). 공통 API 규칙은 `server.md` "API 규칙".
- 서버 ↔ 워커: PostgreSQL 작업 큐와 테이블. 스키마는 서버의 Flyway 마이그레이션이 소유한다.
- 사진 파일: 앱이 객체 저장소에 직접 올리고(presigned URL), 워커가 읽는다.

## 문서

- 문서가 어디 있는지는 `docs/README.md`. 제품 컨셉과 성공 지표는 같은 파일의 원본 기획 문서(기록용).
- 일은 대화에서 바로 시작한다. 이슈가 먼저 있어야 하는 것은 아니다. 완료 기준(Done when)은 PR 본문에 적는다. `/work <할 일 한 줄 | #이슈 번호>`가 PR 하나로 만든다. iOS 화면은 `/try`로 먼저 골라도 된다.
- 나중에 할 일과 아직 정하지 않은 것은 GitHub Issues에 둔다(`/issue`). Linear는 쓰지 않는다. 같은 지적이 PR 둘 이상에서 나오면 `/rule-to-check`로 검사로 옮긴다.
- 처리방침·약관·지원 페이지는 `site/*.html`이 원본이다. 앱은 앱 안 시트로 연다.
- 설계 결정은 `docs/decisions/`, 위험한 곳은 `.claude/rules/risk.md`, 리뷰 기준은 루트 `REVIEW.md`.

## 멈추고 물어볼 때

사람과 대화하며 일할 때는 추측해서 진행하지 않고 아래에서 묻는다. `/work`에서는 묻지 않고, 정한 것을 PR 본문에 적고 이어 간다.

- 문서끼리 어긋나거나, 문서에 없는 결정이 필요할 때
- API 계약을 바꾸는 변경
- 정한 Done when(대화, PR 본문, 이슈)과 다르게 구현해야 할 이유가 생겼을 때 (합의되면 Done when과 관련 규칙·문서도 같이 고친다)
- 새 인프라(Redis 같은 별도 서버)가 필요하거나, 코드 모양을 바꾸는 라이브러리(Lombok, MapStruct 같은 것)를 쓰고 싶을 때. 그 밖의 라이브러리는 각 폴더 규칙의 기준으로 골라 쓰고 PR에 이유를 적는다
- 요청받은 범위 밖의 모듈·폴더를 고쳐야 할 때

## 용어

| 화면 | 코드·문서 |
| --- | --- |
| 되짚어 보기 | `review` (S08, REV) |
| 오늘의 문장 | `reminder` 모듈, `REVIEWS` 테이블 (RVW). 되짚어 보기의 `review`와 헷갈리지 말 것 |
| 연관 있는 문장 | `similar` |
| 문장 | `highlight` |

## 어디서나 지키는 것

- 로그와 이벤트에 문장 본문, 토큰, 이메일 전문을 남기지 않는다.
- 비밀 값(API 키, `.env`, `.p8`·`.pem`)과 실제 사용자 사진을 커밋하지 않는다. 예시는 `.env.example`에. 예외: `worker/tests/fixtures/marks/`의 시험 사진(저장소 주인이 찍은 것, WRK-10).
- 정책 숫자는 코드에 박지 않는다. 서버는 설정에서 읽고, 앱은 `GET /app-config`로 받는다.
- 시간은 UTC로 저장·전달한다. 사용자 현지 시각이 필요한 것만 시간대를 함께 둔다.

## Git

자세한 규칙은 `CONTRIBUTING.md`.

- `main`에 직접 커밋하지 않는다. 브랜치에서 작업하고 PR로 올린다. PR은 `pr-check`가 판정하고 그것이나 사람이 웹에서 머지한다. 에이전트는 머지하지 않는다(`CONTRIBUTING.md` "머지").
- 커밋 메시지와 PR 제목은 한국어, `종류: 무엇을`. 종류는 `feat` `fix` `docs` `chore` `refactor` `test`. 괄호 모듈(scope)은 쓰지 않는다. 끝의 `(SEO-번호)`는 이제 붙이지 않는다. 있던 커밋과 테스트 이름의 `SEO-n`은 그대로 둬도 된다. 새 테스트 이름에는 붙이지 않는다. 예: `feat: 독서 세션 시작 API`

## 끝내기 전에

- 고친 폴더의 규칙에 적힌 테스트를 돌려 통과를 확인한다. 돌리지 못했으면 못 돌렸다고 말한다.
- 화면 문구나 응답 값을 바꿨으면 바뀔 글자와 보간된 문구(`"\(n)개 남기고"`)의 고정 부분으로 테스트 폴더 전체를 grep한다. 기능이 다른 머지된 테스트도 그 값을 판정하거나 준비에 기댈 수 있다. 그리고 전체 테스트를 돌린다.
- 무엇을 바꿨는지, 어떤 테스트로 확인했는지 요약한다.
- 같은 검사가 3번 실패하면 더 고치지 않고 멈춘다. 무엇을 해 봤는지 적고 사람을 부른다.
- 리뷰는 3번까지 돌린다. 그 뒤에는 새로 바뀐 diff만 본다.
