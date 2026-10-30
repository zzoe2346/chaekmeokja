---
name: spec-tests
description: 기능 문서 하나(auth, library, session-capture, review, action, highlights, reminder, settings)의 완료 기준을 HTTP 수준 인수 테스트로 옮겨 PR로 올린다. 구현 전에 사람이 검토·머지하는 "실행되는 명세"다.
argument-hint: "<기능 문서 이름>"
disable-model-invocation: true
---

# /spec-tests $ARGUMENTS

인수 테스트는 사람이 검토해 확정하는 명세다. 머지된 뒤에는 구현이 이 테스트에 맞춰야 하고, 테스트가 구현에 맞춰지면 안 된다(`docs/dev/git.md` "인수 테스트").

## 1. 읽기

- `docs/product/features/$ARGUMENTS.md`의 모든 완료 기준과 정책(P-).
- `docs/dev/api/$ARGUMENTS.md`, `docs/dev/api/conventions.md`(에러 코드, 상태 값, 공통 규칙).
- 결정 기록 `docs/dev/decisions/`.
- 문서끼리 어긋나거나 응답 모양이 정해지지 않은 곳이 있으면 테스트를 지어내지 말고 **한 번에 모아 묻는다.** 답을 받으면 `/decide` 절차로 문서에 남긴 뒤 진행한다.

## 2. 테스트 쓰기

- 위치: `server/src/test/java/com/chaekmeokja/acceptance/<기능>/`. 기능 ID마다 클래스 하나(예: `Ses01StartSessionTest`).
- **HTTP 요청과 응답 수준으로** 쓴다. 구현 클래스(엔티티, 서비스, Repository)를 import하지 않는다. 요청·응답은 API 문서의 JSON 모양 그대로. 사전 상태도 가능하면 API로 만든다. API로 만들 수 없는 상태(자동 종료, 워커 결과)는 테스트 지원 코드(`acceptance/support/`)로 만들고 그 이유를 주석에 적는다.
- 모든 테스트에 `@Tag("pending")`을 붙인다. 아직 구현이 없어서 CI에서 뺀다. 구현 PR이 기능별로 이 태그를 뗀다.
- `@DisplayName`은 `"<기능 ID> <상황> → <기대 결과>"`. 예: `"SES-01 이미 열린 세션이 있으면 → 409 SESSION_ALREADY_OPEN"`.
- 완료 기준 한 줄마다 테스트 하나 이상. 정상 흐름, 에러 코드, 정책 숫자의 경계값(딱 그 값, 하나 넘는 값), 동시 요청 규칙(스레드 여러 개)을 넣는다.
- 공통 테스트: 엔드포인트마다 인증 없음 → 401, 다른 사용자의 리소스 → 404(또는 문서에 정한 코드)를 공통 지원 코드로 붙인다.
- 테스트로 확인할 수 없는 완료 기준(화면 동작, 앱이 지키는 규칙)은 테스트 대신 PR에 "앱 확인 대상"으로 목록을 남긴다.

## 3. 확인

- `./gradlew test -PincludePending`(또는 0단계 뼈대에서 정한 방법)로 pending 테스트만 돌려, **모두 실패하는지** 본다. 구현이 없는데 통과하는 테스트는 아무것도 확인하지 않으므로 고친다. 응답이 없는 실패(404, 연결 실패)여도 된다.
- 기본 `./gradlew test`는 그대로 초록이어야 한다.

## 4. PR

- 제목: `test(<기능>): 인수 테스트 (<ID 범위>)`.
- 리뷰 깊이: **직접 읽기**(사람이 꼼꼼히 보는 PR이다). 자동 머지하지 않는다.
- PR 설명 맨 위에 **완료 기준 대조표**를 넣는다: 기능 ID | 완료 기준 요약 | 테스트 이름 | 비고(테스트로 못 하는 것, 문서에서 해석한 곳). 사람이 이 표와 기능 문서를 나란히 놓고 빠진 곳을 찾을 수 있게.
- 문서를 해석해서 정한 곳(문서가 애매했던 곳)은 "사람이 꼭 볼 곳"에 모두 적는다.
