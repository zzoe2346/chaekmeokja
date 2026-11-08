# docs/CLAUDE.md — 문서 고치기

루트 `CLAUDE.md`에 더해, `docs/`의 문서를 고칠 때 지키는 규칙입니다. 이 폴더가 기준 문서이고, claude.ai의 원본 기획 문서는 기록으로만 남아 고치지 않습니다. 예외로 화면 시안은 claude.ai 캔버스가 기준입니다(`design/README.md`).

## 한 사실은 한 곳에

같은 내용을 두 곳에 쓰면 하나만 고쳐져 어긋난다. 다른 곳에서는 링크로 가리킨다.

| 무엇 | 기준 문서 |
| --- | --- |
| 기능 동작, 완료 기준, 정책 값(P-), API 요청·응답 | 그 기능의 가장 최근 `work/<날짜>-<도메인>-<이름>/` |
| 공통 에러 코드, 상태 값, 앱 설정 | `common/conventions.md` |
| 테이블과 칼럼 | `common/data-model.md` |
| 대안을 비교해 고른 설계 결정 | `dev/decisions/` (ADR) |
| 화면 목록, 탭, 화면별 API, 시안 지도(보드 이름) | `common/screens.md` |
| 화면 시안 | claude.ai 캔버스 "작업 중" 페이지. 저장소에는 보드 이름만 |
| 화면 문구, 화면 표기, 디자인 규칙 | `design/design-system.md` |
| 이벤트 | `common/events.md` |
| 테스트 쓰는 법, 커밋 뒤 고치기, 테스트 함정 | `dev/testing.md` |
| 아직 정하지 않은 것 | `open-questions.md` |

## 바꿀 때 같이 고칠 곳

- **정책 값**: 작업 spec의 정책 표 → `common/conventions.md` "앱 설정"의 `policies`(앱이 쓰는 값이면) → 서버 `application.yml`(코드가 있으면).
- **동작**: `/design`으로 새 작업 폴더를 만든다(`work/README.md`). 머지된 폴더는 고치지 않는다(report.md의 `Reviewed:` 줄만 몰아 보기 PR이 바꾼다). API 계약을 바꾸면 이미 나간 앱이 깨지는지 spec에 적는다.
- **테이블**: `common/data-model.md`의 ERD와 설명을 함께.
- **결정**: 열린 질문을 정하면 `open-questions.md`에서 지운다. 기획 결정은 작업 폴더 spec에, 대안을 비교한 설계 결정은 ADR에 남긴다(`dev/decisions/README.md`).
- **디자인**: 순서는 `design/README.md` "바꿀 때".

## ID

- 기능 ID(`REV-14`)와 정책 ID(`P-REV-03`)는 테스트의 `@DisplayName`에 들어간다(`dev/testing.md`). 지운 ID는 "(결번)"으로 남기고 다시 쓰지 않는다.
- 새 동작을 더하면 새 ID를 붙인다. 읽는 법은 `work/README.md`.

## 쓰는 법

- 완료 기준은 테스트로 옮길 수 있게, 확인 가능한 동작으로 쓴다.
- 화면 문구에는 중앙점(·)을 쓰지 않지만, 문서 본문의 중앙점은 괜찮다.
- 실제 사용자 사진이나 개인 데이터를 넣지 않는다.
- 절 제목, 표 머리, 상태 값(`fixed`, `kept` 같은 것)은 영어로 쓰고, 내용 줄은 한국어로 쓴다(`## Assumptions`, `| Risk | Decision |`). 틀을 새로 만들거나 고칠 때도 제목을 번역하지 않는다.
