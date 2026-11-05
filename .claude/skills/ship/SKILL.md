---
name: ship
description: /build가 올린 스택 PR을 검사하고, 통과하면 머지한다. 검사는 main의 scripts/ship_check.py가 기계로 한다(CI, 테스트 커밋 고정, 고칠 수 있는 곳, 마이그레이션, Review focus, Verify마다 실행·통과, 구현 전 실패). 하나라도 걸리면 머지하지 않고 그 층과 이유만 보여 준다.
argument-hint: "<작업 폴더 이름, 예: 2026-11-05-user-settings>"
disable-model-invocation: true
---

# /ship $ARGUMENTS

`work/$ARGUMENTS/*` 스택을 검사하고 머지한다. Verify는 `/design`이 정하고 `verify-reviewer`가 봤다. 여기서는 코드를 판단하지 않는다. **검사는 스크립트가 하고, 너는 돌리고 결과를 보여 주고 머지만 한다.** 스크립트 결과를 해석해 통과시키지 않는다.

## 0. 시작 조건

하나라도 아니면 머지하지 않고, 무엇이 빠졌는지 보여 준다.

- 작업 트리가 깨끗하다. `git fetch origin`.
- 층마다 PR이 열려 있고 초안이 아니다: `gh stack view --json`.
- **main을 따라잡았다.** 스택 맨 아래가 `origin/main` 위에 있지 않으면(검사 0이 알린다) `gh stack rebase` → `gh stack push`(강제 푸시가 아니라 스택 도구의 푸시) → CI를 기다린 뒤 1부터. rebase가 충돌하면 멈춘다.

## 1. 검사

검사받는 브랜치가 아니라 main의 스크립트를 쓴다(층이 검사를 고쳐 없앨 수 없게).

```bash
T=$(mktemp -d)
git show origin/main:scripts/ship_check.py > "$T/ship_check.py"
git show origin/main:scripts/red_check.py > "$T/red_check.py"
gh pr checks <맨 위 PR> --required --watch    # CI가 끝날 때까지
python3 -I "$T/ship_check.py" $ARGUMENTS --junit auto --red
```

- 종료 코드 0이면 2로, 1이면 "멈출 때"로, 2이면 출력의 이유를 보여 주고 멈춘다(옛 형식 spec, PR 없음 등).
- 검사 번호(출력의 셋째 칸):

| # | 무엇 |
| --- | --- |
| 0 | 스택이 최신 main 위에, 층마다 아래 층 위에 있다. 초안이 아니다 |
| 1 | 필수 CI가 초록 |
| 2 | 테스트 커밋(층의 첫 `test(`)이 채점 기준이다. 그 커밋은 테스트만 바꾼다. 구현 커밋은 있던 테스트 파일을 고치지 않는다. 뒤의 `test(` 커밋은 판정 줄을 지우거나 주석으로 감싸지 않고, 판정을 끄는 줄을 더하지 않는다. `준비 고침` 커밋은 준비 줄만 바꾼다(NOTE Changed setup). 판정 줄은 [`docs/dev/testing.md`](../../../docs/dev/testing.md) "Changing tests after the test commit" |
| 3 | 고칠 수 있는 곳만 바꿨다(허용 목록은 `scripts/ship_check.py` 맨 위). 채점 파일, `server/src/test/resources/`, `.github/`, `.claude/`, `scripts/`, `worker/`, `ios/`, 다른 작업 폴더, 위 층의 intent·spec·plan은 안 된다. 공통 도우미는 더하기만. `build.gradle.kts`는 spec `Dependencies:`에 적은 의존성 줄만 |
| 5 | 있던 마이그레이션을 고치지 않았다. 새 마이그레이션은 main의 마지막보다 큰 번호이고, 지우거나 바꾸는 문장(DROP, RENAME, ALTER … TYPE 등)이 없다 |
| 6 | PR 본문 Review focus가 정해진 네 불릿뿐이고 `Changed expectations: none`, `Unfixed high: none`이다. report.md Risk decisions에 `High` + `kept`가 없다 |
| V | spec Verify ID마다, 이 스택이 바꾼 테스트 클래스에서 `<기능 ID> V<번호> …` 이름의 테스트가 CI에서 실행됐고 통과했다(건너뜀은 실패) |
| red | 층마다 테스트 커밋을 그대로 받아(아래 층 코드 + 이 층 테스트) 새 테스트가 실패한다. 구현 전에도 통과한 테스트는 report.md Not tested에 그 V 번호와 이유가 있으면 NOTE |

- plan의 App-only(서버 테스트로 확인할 수 없는 것)는 검사하지 않는다. 끝에 목록으로만 보여 준다.

## 2. 머지

모든 검사를 통과했을 때만.

- 대조표를 먼저 보여 준다. Verify ID마다 `V<번호> — 테스트 이름 — 층(PR 번호)` 한 줄. PR 본문의 Verify 칸에서 가져온다.
- 그 아래 스크립트의 NOTE 줄과 `docs/work/$ARGUMENTS/report.md`의 Read first·Risk decisions를 보여 준다. 이것 때문에 멈추지는 않는다. 사람은 머지된 뒤 이 파일을 보고 뒤집을 것을 `/design`이나 `fix/…` PR로 넘긴다.
- 맨 위 층을 받고(`gh stack checkout work/$ARGUMENTS/<맨 위 층>`) **번호 없이** `gh stack merge --yes --squash`. 맨 숫자는 스택 번호로 먼저 읽히므로 PR 번호를 넘기지 않는다. 스택 전체가 한 번에 머지되거나 하나도 머지되지 않는다.
- `git switch main && git pull`로 받고, PR이 모두 merged인지 `gh pr view <PR> --json state`로 확인한다.

## 3. 끝

보여 줄 것:

- 머지한 PR 번호와 한 줄 설명(아래 층부터)
- plan의 App-only, Deferred, report.md Read first
- 이 기능으로 로드맵에서 함께 써 볼 수 있는 기능 묶음이 끝났으면 "묶음 끝 점검(시나리오 테스트, 부하, QA)을 할 때"라고 한 줄
- `PushNotification` 도구가 있으면 한 줄로 알린다(`<폴더> 머지: 가정 <n>개, 둔 위험 <n>개, 확인 안 한 것 <n>개`). report.md의 절마다 줄 수를 센다.
- `/queue`에서 불렸으면 `/queue`의 다음 차례로 돌아간다.

## 멈출 때

머지하지 않는다.

- 스크립트의 FAIL 줄을 그대로 보여 준다(층, 검사 번호, 파일·줄). 코드 전체가 아니라 그 줄만.
- report.md 맨 위 `Stopped:` 줄을 `ship: PR #<번호> 검사 <번호>`로 바꿔 맨 위 층에 커밋하고 푸시한다. `/queue`가 이 줄을 보고 다시 꺼내지 않는다.
- 고르는 길: "그대로 머지"(사람이 채팅으로 말하면 2로 간다), "`/build $ARGUMENTS`로 고치기".
- `PushNotification` 도구가 있으면 한 줄로 알린다(`<폴더> /ship 멈춤: PR #<번호> 검사 <번호>`).

## 하지 않는 것

- 검사를 통과시키려고 코드, 테스트, PR 본문을 고치지 않는다. 고치는 것은 `/build`다. `Stopped:` 줄과 0의 rebase만 한다.
- 스크립트를 고치거나 다른 검사로 대신하지 않는다. 스크립트가 틀렸다고 보이면 멈추고 사람에게 말한다.
- CI가 실패하거나 끝나지 않은 PR을 머지하지 않는다.
- 이 스택 밖의 PR을 머지하지 않는다. 그 밖의 푸시·머지 규칙은 `docs/dev/git.md` "PR".
