---
paths:
  - "docs/**"
  - "site/**"
---

# 문서 (docs/)

루트 `CLAUDE.md`에 더해, `docs/`의 문서를 고칠 때 지키는 규칙이다. `docs/`에는 ADR(`decisions/`)만 둔다. 처리방침·약관·지원 페이지는 루트 `site/`의 정적 HTML이다. 사실(API 모양, 테이블, 화면, 토큰)의 기준은 코드이고, 에이전트가 지킬 규칙은 `.claude/rules/`에 둔다. claude.ai의 원본 기획 문서는 기록으로만 남아 고치지 않는다.

## 한 사실은 한 곳에

같은 내용을 두 곳에 쓰면 하나만 고쳐져 어긋난다. 다른 곳에서는 링크나 이름으로 가리킨다. 코드 주석은 md 문서를 가리키지 않는다(이유는 주석 안에, ADR은 번호로).

| 무엇 | 기준 |
| --- | --- |
| 완료 기준(Done when) | PR 본문 |
| 나중에 할 일, 아직 정하지 않은 것 | GitHub Issues |
| 리뷰 기준 | 루트 `REVIEW.md` |
| 제품 컨셉, 성공 지표 | `docs/README.md`의 원본 기획 문서(기록용) |
| API 요청·응답 | 서버 코드가 만드는 `server/openapi.yaml` |
| 공통 API 규칙 | `.claude/rules/server.md` "API 규칙" |
| 에러 코드 | 서버 `ErrorCode` (상수 주석에 언제·앱이 할 일) |
| 상태 값, 앱 설정 | `server/openapi.yaml`, 서버 `PolicyProperties`·`application.yml` |
| 테이블과 칼럼 | 서버 Flyway 마이그레이션 |
| 대안을 비교해 고른 설계 결정 | `docs/decisions/` (ADR) |
| 폴더별 규칙, 테스트 쓰는 법, 위험한 곳 | `.claude/rules/` |
| 브랜치·커밋·PR·머지 | `CONTRIBUTING.md` |
| 운영 절차 | `ops/README.md` |

## 바꿀 때 같이 고칠 곳

- **정책 값**: 서버 `application.yml`(`chaekmeokja.policies`)에서 바꾼다. 앱이 쓰는 값이면 `GET /app-config`로 나가고 `AppConfigApiTest`의 기대 값도 같이 고친다.
- **동작**: 대화에서 바로 시작해도 된다. Done when은 PR 본문에 적는다. API 계약을 바꾸면 이미 나간 앱이 깨지는지 PR 본문에 적는다.
- **결정**: 아직 정하지 않은 것 → GitHub Issues(`/issue`). 정하면 그 이슈를 닫는다. 대안을 비교한 설계 결정은 ADR에 남긴다(`docs/decisions/README.md`).
- **법률 문서**: `site/*.html`이 원본 하나다. 고치면 `pr-check`가 block한다(privacy). Vercel이 main의 `site/`를 chaekmeokja.jeongseonghun.com으로 그대로 보낸다(`vercel.json`). 앱은 Info.plist의 `TermsURL`·`PrivacyURL`·`SupportURL`을 앱 안 시트로 연다. 필수 항목은 `LegalPagesTests`가 본다.

## 쓰는 법

- 화면 문구에는 중앙점(·)을 쓰지 않지만, 문서 본문의 중앙점은 괜찮다.
- 실제 사용자 사진이나 개인 데이터를 넣지 않는다.
- 절 제목, 표 머리, 상태 값(`fixed`, `kept` 같은 것)은 영어로 쓰고, 내용 줄은 한국어로 쓴다(`## Assumptions`, `| Risk | Decision |`). 틀을 새로 만들거나 고칠 때도 제목을 번역하지 않는다.
