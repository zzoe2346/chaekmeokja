# Git 규칙

혼자 하는 프로젝트지만 PR과 커밋이 설계 기록이 되도록 최소한의 규칙을 둔다. Claude Code도 이 규칙을 따른다.

## 저장소

- 한 저장소(모노레포)에 `server/`(Spring Boot), `worker/`(Python), `ios/`(SwiftUI), `docs/`를 둔다. 기능 하나가 서버·iOS·문서를 함께 바꾸면 한 스택으로 묶는다(아래 "PR").
- GitHub 비공개 저장소. 공개로 바꿀 때는 비밀 값과 개인 데이터가 없는지 다시 확인한다.

## 브랜치

- `main`은 항상 빌드와 테스트가 통과하는 상태. 직접 푸시하지 않고 PR로만 머지한다(브랜치 보호 + CI 통과 필수).
- 작업 브랜치: `종류/이름`(예: `chore/skeleton`, `docs/decisions`). 작업 폴더의 스택 층은 `work/<폴더>/<층>`(예: `work/2026-12-10-reminder-30min/docs`, `…/api`).
  - `feat/03-books-sessions`, `fix/session-auto-end`, `docs/no-middle-dot`, `chore/ci`
- 종류: `feat`(기능), `fix`(버그), `docs`(문서만), `chore`(설정·빌드·의존성), `refactor`(동작이 같은 구조 변경), `test`(테스트만)

## 커밋 메시지

한국어로 쓴다. 형식은 Conventional Commits에 기능 ID를 붙인다.

```
종류(모듈): 무엇을 했는지 (관련 ID)

- 왜 이렇게 했는지, 주의할 점 (필요할 때만)
```

- 모듈: `server/CLAUDE.md` "패키지 구조"의 패키지 이름 또는 `worker`, `ios`, `docs`, `tooling`.
- 첫 줄은 50자 안팎, 끝에 마침표를 찍지 않는다. 아래 예처럼 "~하기"나 명사로 짧게 끝낸다.
- 관련 기능·정책 ID(`SES-04`, `P-SES-02`)를 괄호에 넣는다. `git log --grep SES-04`로 기능의 변경 이력을 찾을 수 있다.

예:

```
feat(session): 시작 후 6시간 자동 종료 스케줄러 (SES-04, P-SES-02)
fix(review): 늦게 올라온 사진이 찍은 순서 자리에 들어가지 않던 문제 (REV-15)
docs(product): 화면 문구에서 중앙점 빼기
chore(tooling): GitHub Actions에 테스트 작업 추가
```

## PR

- 작업 하나는 스택 하나(`gh stack`)로 작게 쌓는다. 층 하나는 한 문장으로 설명되는 관심사 하나다.
- 폴더 없이 하는 것(목록은 [`work/README.md`](../work/README.md) "폴더")은 `종류/이름` 브랜치로 바로 PR을 낸다.
- Linear 이슈가 있는 일이면 PR 본문 `Linear:` 줄에 `Fixes SEO-<n>`을 적는다(`work/README.md` "Linear").
- 설명은 `.github/pull_request_template.md`를 채운다.
- 머지는 **Squash merge**다. PR 제목이 `main`의 커밋 메시지가 되므로 PR 제목도 위 커밋 형식으로 쓴다.
  - 작업 폴더의 스택: `/ship`이 CI, Verify마다 테스트, 테스트 커밋 뒤 테스트를 고치지 않았는지 등을 검사하고 통과하면 머지한다. 걸리면 `/ship`이 고칠 수 있는 것은 고치고, 안 되면 Stopped를 남긴다. 사람이 보는 곳은 PR이 아니라 `/design`의 intent·위험 결정과 몰아 보기다(`docs/work/README.md`).
  - 그 밖의 PR(폴더 없이 하는 것): 사람이 머지한다. 사람이 채팅으로 "머지해"라고 하면 에이전트가 그 PR 하나를 머지한다(CI 초록 확인, 브랜치가 뒤처졌으면 `gh pr update-branch` 뒤 다시 확인).
  - 예외, **검사 오탐 고침**: 아래를 모두 채우면 에이전트가 CI 초록을 보고 스스로 머지한다. PR 본문에 "오탐 고침: 멈춘 PR #<번호>, 검사 <번호>"를 적고, 머지 뒤 `lessons.md`에 그 PR 번호로 한 줄 더한다. 사람은 "#N 되돌려"로 되돌린다.
    - 바꾼 곳이 `scripts/`뿐이다.
    - 실제로 멈췄던 입력을 `scripts/test_scripts.py`에 회귀 시험으로 넣었고, 그 시험이 고치기 전에 실패한다.
    - 검사를 빼거나, FAIL을 NOTE로 바꾸거나, 판정 대상을 줄이지 않는다. 못 찾던 올바른 것을 찾게 하는 고침만이다.
    - 하나라도 아니면(검사를 느슨하게, `.github/`·`.claude/`·빌드 설정) 지금처럼 사람이 "머지해"로 머지한다.
  - GitHub 자동 머지는 켜지 않는다.
- 작업 범위 밖의 모듈이 바뀌었으면 이유를 PR에 적는다(`common/architecture.md` "모듈 경계").
- 기능 PR이 머지되면 `docs/dev/roadmap.md`의 그 기능 줄 상태 칸에 PR 번호가 있어야 한다. 스택은 `/build`가 맨 위 층에 미리 적는다.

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
