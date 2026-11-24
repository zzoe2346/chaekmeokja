# Git 규칙

혼자 하는 프로젝트지만 PR과 커밋이 설계 기록이 되도록 최소한의 규칙을 둔다. Claude Code도 이 규칙을 따른다.

## 저장소

- 한 저장소(모노레포)에 `server/`(Spring Boot), `worker/`(Python), `ios/`(SwiftUI), `docs/`를 둔다. 기능 하나가 서버·iOS·문서를 함께 바꾸면 한 PR로 묶는다(아래 "PR").
- GitHub 비공개 저장소. 공개로 바꿀 때는 비밀 값과 개인 데이터가 없는지 다시 확인한다.

## 브랜치

- `main`은 항상 빌드와 테스트가 통과하는 상태. 직접 푸시하지 않고 PR로만 머지한다(아래 "머지").
- 작업 브랜치: `종류/이름`(예: `chore/skeleton`, `docs/decisions`). `/work`는 `종류/seo-n-이름`. `/try`의 탐색 브랜치는 `try/SEO-n`이고 PR로 가지 않는다(hook이 막는다).
  - `feat/03-books-sessions`, `fix/session-auto-end`, `docs/no-middle-dot`, `chore/ci`
- 종류: `feat`(기능), `fix`(버그), `docs`(문서만), `chore`(설정·빌드·의존성), `refactor`(동작이 같은 구조 변경), `test`(테스트만)

## 커밋 메시지

한국어로 쓴다. PR 제목도 같은 꼴이다(squash 머지라 PR 제목이 `main`의 커밋이 된다. `pr-check`는 PR 제목만 본다).

```
종류: 무엇을 했는지 (SEO-번호)

- 왜 이렇게 했는지, 주의할 점 (필요할 때만)
```

- 종류는 위 6개(`feat` `fix` `docs` `chore` `refactor` `test`)만. 신뢰 지표가 `fix`를, `pr-check`가 `test`(테스트 커밋 순서)를 읽는다.
- 괄호 모듈(scope)은 쓰지 않는다.
- 끝 괄호는 Linear 이슈 번호 하나. 이슈가 없는 일이면 뺀다. 옛 기능 ID(`SES-04`)는 넣지 않는다.
- 첫 줄은 50자 안팎, 끝에 마침표를 찍지 않는다. "~하기"나 명사로 짧게 끝낸다.

예:

```
feat: 시작 후 6시간 자동 종료 스케줄러 (SEO-140)
fix: 늦게 올라온 사진이 찍은 순서 자리에 들어가지 않던 문제 (SEO-141)
docs: 화면 문구에서 중앙점 빼기
test: 서재 첫 책 카드 (SEO-142)
```

## PR

- 이슈 하나는 PR 하나(`/work`). 크면 이슈의 Agent notes대로 나누고, `Fixes SEO-<n>`은 마지막 PR 본문에만 적는다.
- 설명은 `.github/pull_request_template.md`를 채운다(`/work`의 본문 틀과 같다).
- 머지는 **Squash merge**다. PR 제목은 위 "커밋 메시지" 꼴로 쓴다. 판정과 머지는 아래 "머지".
- 작업 범위 밖의 모듈이 바뀌었으면 이유를 PR에 적는다(`common/architecture.md` "모듈 경계").

## 머지

판정은 사람도 스킬도 아니고 CI의 `pr-check`(`.github/workflows/pr-check.yml`, `scripts/pr_check.py`)가 한다. 결과는 PR head 커밋의 상태 `pr-check`로 남는다.
판정 보기: `gh pr checks <번호>`의 `pr-check` 줄. 자세한 줄(`FAIL`·`BLOCK`·`WAIT`)은 그 링크의 실행 요약에 있다.

- `pr-check`는 `pull_request_target`과 `workflow_run`으로 늘 **main 쪽** 스크립트로 돈다. PR 코드를 체크아웃하거나 실행하지 않고 API로 메타데이터·diff·커밋·다른 CI 결과만 읽는다. 그래서 PR이 검사를 고쳐도 그 PR의 판정은 바뀌지 않는다.
- 보는 것: PR 제목 `종류: 무엇을 (SEO-번호)`(종류는 위 6개, 번호는 생략 가능), 마이그레이션 규칙(있던 것 고치지 않음, 번호는 main보다 큼), 테스트 커밋(`test: …`)이 구현 커밋보다 먼저, 본문 `## Verification` 표의 테스트가 이 PR이 새로 만든 것이고 CI에서 통과함, 다른 CI가 초록, `block` 게이트.
- `block`: diff가 `scripts/pr_check.py` 맨 위의 block 항목(스키마 변경, API 계약 깨짐, 인증, 계정 삭제, 의존성·인프라, 개인정보·심사, 테스트 약화, 검사 자체, iOS 푸시·로그인)에 걸리면 `pr-check`가 PR에 `block` 라벨을 붙인다. 리뷰 에이전트도 붙일 수 있다. `block`이 있으면 사람이 `block-approved` 라벨을 붙일 때까지 실패다.
- `block-approved`를 붙이고 떼는 것, `block`을 떼는 것은 사람만 한다. 에이전트와 사람이 같은 GitHub 계정이라 `.claude/hooks/guard-gates.sh`(PreToolUse)가 그런 명령을 막는다. `try/` 브랜치로 PR을 여는 것도 막는다.
- 머지는 `pr-check`가 한다(자동 머지). 판정이 통과(다른 CI 초록 포함)한 PR을 `GITHUB_TOKEN`으로 squash 머지한다. 초안, main이 아닌 기준, `work/` 브랜치는 머지하지 않는다.
- 비상 정지: 저장소 변수 `PR_CHECK_MERGE=false`를 두면 머지하지 않고 판정만 남긴다. 평소에는 변수를 두지 않는다.
- 에이전트는 머지하지 않는다. `gh pr merge`와 `gh api -X PUT …/pulls/N/merge`는 hook이 막는다. `block-approved`를 붙이면 `pr-check`가 다시 돌아 머지한다. 비상 정지 중에는 사람이 웹에서 머지한다.
- **보호 없음**: 비공개 무료 저장소라 브랜치 보호(필수 검사)와 GitHub 자동 머지(`gh pr merge --auto`)를 쓸 수 없다(API 403). 그래서 사람이 웹에서 손으로 머지하면 `pr-check`를 건너뛴다. 손으로 머지할 때는 `pr-check` 상태가 초록인지 먼저 본다.
- **봇 머지는 main 푸시 CI를 띄우지 않는다**: `GITHUB_TOKEN`으로 한 머지는 새 워크플로를 띄우지 않는다(GitHub 규칙). 그래서 `server-ci` 등의 `push: main` 실행이 돌지 않는다. PR에서 돈 CI가 그 대신이다.
- Verification 표 꼴: `| Done when | 테스트 | 그 밖의 확인 |`. 테스트 이름은 `테스트` 칸에만 `백틱`으로 쓴다(`@DisplayName`·`@Test("…")`·`@pytest.mark.display`의 글). 다른 칸의 백틱은 보지 않는다. `테스트` 칸이 빈 줄(스크린샷 등)은 사람이 본다.

## CI 러너

- `server-ci.yml`의 러너는 저장소 변수 `RUNNER_LABELS`(JSON)로 고른다. 없으면 GitHub 서버(`ubuntu-latest`).
- 개발 Mac을 셀프 호스티드 러너로 쓴다(`["self-hosted","macOS"]`). 러너는 `~/actions-runner`, launchd 서비스로 뜬다(`./svc.sh status`).
- Mac이 꺼지거나 잠들면 CI가 대기열에서 기다린다. Docker(colima)가 떠 있어야 Testcontainers가 돈다. Docker 설정은 `~/actions-runner/.env`.
- GitHub 서버로 되돌리려면 변수를 지운다.
- `worker-ci.yml`은 `server-ci.yml`처럼 `RUNNER_LABELS`를 따른다. Testcontainers라 Docker만 있으면 되고, `uv`는 잡이 설치한다.
- `ios-ci.yml`의 `ios-test`는 변수와 상관없이 늘 이 Mac(`[self-hosted, macOS]`)에서 돈다. Xcode와 시뮬레이터 `iPhone 17`이 있어야 한다. `changes`는 `RUNNER_LABELS`를 따른다.
- 지금 `RUNNER_LABELS`가 `["self-hosted","server"]`라 모든 잡이 이 Mac의 러너 셋(`chaekmeokja-mac`, `-2`, `-3`)에서 돈다. 변수를 지우면 GitHub 서버 분(무료 플랜 월 2,000분)을 쓴다. 2026-11 초에 다 썼다.
- 모든 실행이 잡 0개, 워크플로 이름 `BuildFailed`, `startup_failure`로 끝나면 워크플로가 아니라 계정을 본다. `github.com/settings/billing`의 결제 실패 알림과 Budgets(Actions가 `Usage blocked`인지)다. 2026-11-09에는 결제 실패였고 결제 수단을 고치자 풀렸다. 시작하지 못한 실행은 다시 돌릴 수 없으니, PR 본문을 다시 저장해(`edited`) 새로 띄운다.

## 하지 않는 것

- 비밀 값(API 키, `.env`, 인증서 `.p8`·`.pem`)과 실제 사용자 사진을 커밋하지 않는다. 예시 값은 `.env.example`에.
- `main`에 강제 푸시하지 않는다.
- 생성 파일(빌드 결과, IDE 설정)을 커밋하지 않는다(`.gitignore`).
