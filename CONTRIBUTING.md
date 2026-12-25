# Git 규칙

혼자 하는 프로젝트지만 PR과 커밋이 설계 기록이 되도록 최소한의 규칙을 둔다. Claude Code도 이 규칙을 따른다.

## 저장소

- 한 저장소(모노레포)에 `server/`(Spring Boot), `worker/`(Python), `ios/`(SwiftUI), `ops/`(운영), `docs/`(ADR), `site/`(처리방침·약관·지원 페이지)를 둔다. 기능 하나가 서버·iOS·문서를 함께 바꾸면 한 PR로 묶는다(아래 "PR").
- GitHub 공개 저장소다. 비밀 값과 개인 데이터가 들어가면 안 된다(아래 "하지 않는 것").

## 브랜치

- `main`은 항상 빌드와 테스트가 통과하는 상태. 직접 푸시하지 않고 PR로만 머지한다(아래 "머지").
- `pr-media/<PR 번호>`는 PR 댓글에 거는 그림만 담는다. PR로 열지 않고, 그 PR이 머지되거나 닫히면 지운다.
- 작업 브랜치: `종류/이름`(예: `chore/skeleton`, `docs/decisions`). `/work`도 같은 꼴이다. `/try`의 탐색 브랜치는 `try/<짧은 이름>`이고 PR로 가지 않는다(hook이 막는다).
  - `feat/03-books-sessions`, `fix/session-auto-end`, `docs/no-middle-dot`, `chore/ci`
- 종류: `feat`(기능), `fix`(버그), `docs`(문서만), `chore`(설정·빌드·의존성), `refactor`(동작이 같은 구조 변경), `test`(테스트만)

## 커밋 메시지

한국어로 쓴다. PR 제목도 같은 꼴이다(squash 머지라 PR 제목이 `main`의 커밋이 된다. `pr-check`는 PR 제목만 본다).

```
종류: 무엇을 했는지

- 왜 이렇게 했는지, 주의할 점 (필요할 때만)
```

- 종류는 위 6개(`feat` `fix` `docs` `chore` `refactor` `test`)만. 신뢰 지표가 `fix`를 읽는다.
- 괄호 모듈(scope)은 쓰지 않는다.
- 끝에 이슈 번호 괄호를 붙이지 않는다. 옛 기능 ID(`SES-04`)도 넣지 않는다. 있던 커밋과 테스트 이름의 `SEO-n`은 그대로 둬도 된다.
- 첫 줄은 50자 안팎, 끝에 마침표를 찍지 않는다. "~하기"나 명사로 짧게 끝낸다.

예:

```
feat: 시작 후 6시간 자동 종료 스케줄러
fix: 늦게 올라온 사진이 찍은 순서 자리에 들어가지 않던 문제
docs: 화면 문구에서 중앙점 빼기
test: 서재 첫 책 카드
```

## PR

- 이슈 하나는 PR 하나(`/work`). 크면 이슈의 Agent notes대로 나누고, `Fixes #<번호>`는 마지막 PR 본문에만 적는다.
- 설명은 `.github/pull_request_template.md`를 채운다: Why, Testing, Risk and rollback, Not tested. 본문 틀은 사람이 읽으려고 두는 것이고 `pr-check`가 판정하지 않는다.
- 머지는 **Squash merge**다. PR 제목은 위 "커밋 메시지" 꼴로 쓴다. 판정과 머지는 아래 "머지".
- 작업 범위 밖의 모듈이 바뀌었으면 이유를 PR에 적는다.

## 머지

판정은 사람도 스킬도 아니고 CI의 `pr-check`(`.github/workflows/pr-check.yml`, `scripts/pr_check.py`)가 한다. 결과는 PR head 커밋의 상태 `pr-check`로 남는다.
판정 보기: `gh pr checks <번호>`의 `pr-check` 줄. 자세한 줄(`FAIL`·`BLOCK`·`WAIT`)은 그 링크의 실행 요약에 있다.

- `pr-check`는 `workflow_run`으로만 돌아서 늘 **main 쪽** 스크립트로 돈다. PR 코드를 체크아웃하거나 실행하지 않고 API로 메타데이터·diff·다른 CI 결과만 읽는다. 그래서 PR이 검사를 고쳐도 그 PR의 판정은 바뀌지 않는다.
  - 언제 도나: server·ios·worker-ci가 끝날 때, 그리고 CI가 돌지 않는 이벤트(라벨 붙이고 떼기, 초안을 Ready로)를 받는 `pr-event`가 끝날 때. `pr-event`는 검사하지 않고 신호만 낸다.
  - `pull_request_target`은 쓰지 않는다. GitHub이 공개 저장소에서 기본으로 막는다(2026-12-09부터 `startup_failure`).
  - `pr-event.yml`이 없는 브랜치(그 전에 딴 브랜치)는 라벨을 바꿔도 다시 돌지 않는다. `main`을 받으면 된다.
- 보는 것: PR 제목 `종류: 무엇을`(종류는 위 6개), 마이그레이션 규칙(있던 것 고치지 않음, 번호는 main보다 큼), 다른 CI가 초록, `block` 게이트.
- 보지 않는 것: 커밋 순서(테스트 커밋이 먼저인지)와 PR 본문의 꼴. 테스트가 통과했는지는 다른 CI가 판정한다.
- `block`: 사람이 꼭 봐야 하는 **변경의 종류**에만 건다. diff가 아래에 걸리면 `pr-check`가 PR에 `block` 라벨을 붙인다. 리뷰 에이전트도 붙일 수 있다. `block`이 있으면 사람이 `block-approved` 라벨을 붙일 때까지 실패다. 경로 목록의 단일 출처는 `scripts/pr_check.py` 맨 위다.
  - 로그인·인증·푸시: 서버 `auth/`, 앱의 `APIClient/Auth/`·`Features/SignIn/`·`Features/Push/`·`AppDelegate.swift`
  - 계정 삭제: 서버 `user/`의 `Account*.java`, openapi의 새 DELETE
  - 의존성·운영 설정: Gradle·`Dockerfile`·`pyproject.toml`·`uv.lock`·`Package.swift`, `ops/`의 문서(md)가 아닌 파일
  - 개인정보·심사: `PrivacyInfo.xcprivacy`, `Info.plist`, `.entitlements`, 법률 문서 본문(`site/privacy.html`, `site/terms.html`)
  - 검사 자체: `scripts/`, `.github/`, `.claude/hooks/`, `.claude/settings*.json`, 구조 규칙 테스트와 테스트 설정 파일
  - diff 내용으로 보는 것: 스키마 변경(있던 것을 지우거나 바꾸는 마이그레이션), API 계약 깨짐(openapi에서 지우기·타입 바꾸기·required 더하기), 테스트 약화(서버·워커는 머지된 테스트의 판정 줄을 고치거나 지움. iOS는 테스트 파일을 지우거나 판정을 끄는 줄을 더할 때만)
- `block`을 걸지 않는 것: 지침 글(`.claude/rules/`·`.claude/skills/`·`.claude/agents/`, `CLAUDE.md`), 운영 문서(`ops/**/*.md`), 법률 본문이 아닌 `site/` 파일(지원 페이지, 스타일).
- `block-approved`를 붙이고 떼는 것, `block`을 떼는 것은 사람만 한다. 에이전트와 사람이 같은 GitHub 계정이라 `.claude/hooks/guard-gates.sh`(PreToolUse)가 그런 명령을 막는다. `try/` 브랜치로 PR을 여는 것도 막는다.
- 머지는 `pr-check`가 한다(자동 머지). 판정이 통과(다른 CI 초록 포함)한 PR을 `GITHUB_TOKEN`으로 squash 머지한다. 초안, main이 아닌 기준은 머지하지 않는다.
- 비상 정지: 저장소 변수 `PR_CHECK_MERGE=false`를 두면 머지하지 않고 판정만 남긴다. 평소에는 변수를 두지 않는다.
- 에이전트는 머지하지 않는다. `gh pr merge`와 `gh api -X PUT …/pulls/N/merge`는 hook이 막는다. `block-approved`를 붙이면 `pr-check`가 다시 돌아 머지한다. 비상 정지 중에는 사람이 웹에서 머지한다.
- CI가 어느 러너에서 도는지는 `ops/README.md` "CI 러너".
- **브랜치 보호**: `main`은 필수 검사(`changes`, `server-test`, `ios-test`, `worker-test`)가 초록이고 PR이 `main`의 최신 커밋을 담고 있어야 머지된다. 관리자도 같다. 그래서 PR 하나가 머지되면 열려 있던 다른 PR은 `main`을 받아 CI를 다시 돌려야 한다. 서로 기대지 않는 작은 변경 여럿은 PR 하나로 묶어 CI를 한 번만 돌린다.
- **봇 머지는 main 푸시 CI를 띄우지 않는다**: `GITHUB_TOKEN`으로 한 머지는 새 워크플로를 띄우지 않는다(GitHub 규칙). 그래서 `server-ci` 등의 `push: main` 실행이 돌지 않는다. PR에서 돈 CI가 그 대신이다.

## 하지 않는 것

- 비밀 값(API 키, `.env`, 인증서 `.p8`·`.pem`)과 실제 사용자 사진을 커밋하지 않는다. 예시 값은 `.env.example`에.
- `main`에 강제 푸시하지 않는다.
- 생성 파일(빌드 결과, IDE 설정)을 커밋하지 않는다(`.gitignore`).
