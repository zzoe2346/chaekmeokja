---
name: ship
description: /build가 올린 스택 PR을 검사하고, 통과하면 머지한다. 검사는 main의 scripts/ship_check.py가 기계로 한다(CI, 테스트 커밋 고정, 고칠 수 있는 곳, 마이그레이션, Review focus, Verify마다 실행·통과, 구현 전 실패). 걸리면 고칠 수 있는 것은 두 번까지 고쳐 보고, 그래도 안 되면 Stopped를 남긴다.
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
git show origin/main:scripts/test_names.py > "$T/test_names.py"         # 두 스크립트가 import한다
git show origin/main:scripts/xcresult_junit.py > "$T/xcresult_junit.py"
gh pr checks <맨 위 PR> --required --watch    # CI가 끝날 때까지. 아래 "CI 기다리기"
python3 -I "$T/ship_check.py" $ARGUMENTS --junit auto --red
```

- **CI 기다리기**: 층마다 `gh pr checks <PR> --watch`를 백그라운드로 띄우고, 모든 층이 끝났다는 알림을 받을 때까지 기다린다. 기다리는 명령 없이 "CI를 기다리는 중"이라고만 남기고 턴을 끝내지 않는다. 그러면 아무도 깨우지 않는다.
- **CI가 시작하지 못하면**: 실행이 잡 0개 `startup_failure`로 끝나고 다시 띄워도 같으면 워크플로가 아니라 계정 쪽이다(`docs/dev/git.md` "CI 러너"). `Stopped: ship: CI가 시작하지 못함(startup_failure)`을 남기고 멈춘다.
- 종료 코드 0이면 2로, 1이면 "걸렸을 때"로, 2이면 출력의 이유를 보여 주고 "멈출 때"로 간다(옛 형식 spec, PR 없음 등).
- 검사 번호(출력의 셋째 칸):

| # | 무엇 |
| --- | --- |
| 0 | 스택이 최신 main 위에, 층마다 아래 층 위에 있다. 초안이 아니다 |
| 1 | 필수 CI가 초록 |
| 2 | 테스트 커밋(층의 첫 `test(`)이 채점 기준이다. 그 커밋은 테스트만 바꾼다. 구현 커밋은 있던 테스트 파일을 고치지 않는다. 뒤의 `test(` 커밋은 판정 줄을 지우거나 주석으로 감싸지 않고, 판정을 끄는 줄을 더하지 않는다. `준비 고침` 커밋은 준비 줄만 바꾼다(NOTE Changed setup). 판정 줄은 [`docs/dev/testing.md`](../../../docs/dev/testing.md) "Changing tests after the test commit"(Swift는 "Worker and iOS") |
| 3 | 고칠 수 있는 곳만 바꿨다(허용 목록은 `scripts/ship_check.py` 맨 위). 채점 파일(ios의 `.swift-format`, `Chaekmeokja.xctestplan`, 워커의 `tests/conftest.py`, `tests/test_boundaries.py` 포함. main에 없던 것을 만드는 것은 NOTE), `server/src/test/resources/`, `.github/`, `.claude/`, `scripts/`, `worker/`의 `src/`·`tests/`·`pyproject.toml`·`uv.lock`·`.python-version` 밖, 다른 작업 폴더, 위 층의 intent·spec·plan은 안 된다. 공통 도우미는 더하기만. `build.gradle.kts`, `ios/**/Package.swift`의 `.package(`, 워커 `pyproject.toml`의 의존성 배열은 spec `Dependencies:`에 적은 의존성만. `.xcodeproj`에 원격 Swift 패키지(`XCRemoteSwiftPackageReference`)는 늘 안 된다 |
| 5 | 있던 마이그레이션을 고치지 않았다. 새 마이그레이션은 main의 마지막보다 큰 번호이고, 지우거나 바꾸는 문장(DROP, RENAME, ALTER … TYPE 등)이 없다 |
| 6 | PR 본문 Review focus가 정해진 네 불릿뿐이고 `Changed expectations: none`, `Unfixed high: none`이다. report.md Risk decisions에 `High` + `kept`가 없다 |
| V | spec Verify ID마다, 이 스택이 바꾼 테스트 클래스(Swift는 파일 이름 = 스위트, 워커는 모듈 `tests.test_x`)에서 `<기능 ID> V<번호> …` 이름의 테스트가 CI(`server-ci`의 `server-test-results`, `ios-ci`의 `ios-junit`, `worker-ci`의 `worker-test-results`)에서 실행됐고 통과했다(건너뜀·`withKnownIssue`는 실패) |
| red | 층마다 테스트 커밋을 그대로 받아(아래 층 코드 + 이 층 테스트) 새 테스트가 실패한다. iOS 테스트는 이 Mac에서 `xcodebuild test`로 돌리고, 빌드가 안 되는 것도 실패로 친다. 구현 전에도 통과한 테스트는 report.md Not tested에 그 V 번호와 이유가 있으면 NOTE |

- plan의 App-only(자동 테스트로 확인할 수 없는 것)는 검사하지 않는다. 끝에 목록으로만 보여 준다.

## 2. 머지

모든 검사를 통과했을 때만.

- 대조표를 먼저 보여 준다. Verify ID마다 `V<번호> — 테스트 이름 — 층(PR 번호)` 한 줄. PR 본문의 Verify 칸에서 가져온다.
- 그 아래 스크립트의 NOTE 줄과 `docs/work/$ARGUMENTS/report.md`의 Read first·Risk decisions를 보여 준다. 이것 때문에 멈추지는 않는다. 사람은 몰아 보기에서 이 파일을 보고 뒤집을 것을 고른다.
- 맨 위 층을 받고(`gh stack checkout work/$ARGUMENTS/<맨 위 층>`) **번호 없이** `gh stack merge --yes --squash`. 맨 숫자는 스택 번호로 먼저 읽히므로 PR 번호를 넘기지 않는다. 스택 전체가 한 번에 머지되거나 하나도 머지되지 않는다.
- `git switch main && git pull`로 받고, PR이 모두 merged인지 `gh pr view <PR> --json state`로 확인한다.
- main에 들어간 squash 커밋 제목을 PR 제목과 맞대 본다(`git log --format=%s -<층 수>`, 끝의 `(#<번호>)`로 짝짓기). 한 층씩 밀려 있으면 main은 고치지 않고(강제 푸시 금지) 맨 위 PR에 댓글로 맞는 짝을 적고, 끝 보고에 적는다.
- Linear 도구가 있고 spec에 `linear:` 이슈가 있으면 Done인지 본다. 아니면 Done으로 바꾼다. report.md에 Read first나 `kept`가 있으면 `몰아 보기` 라벨을 붙이고, 줄 수를 댓글 한 줄로 남긴다(`Read first <n>, kept <n>`).

## 3. 끝

보여 줄 것:

- 머지한 PR 번호와 한 줄 설명(아래 층부터)
- plan의 App-only, Deferred, report.md Read first
- 이 기능으로 로드맵에서 함께 써 볼 수 있는 기능 묶음이 끝났으면 "묶음 끝 점검(시나리오 테스트, 부하, QA)을 할 때"라고 한 줄
- `PushNotification` 도구가 있으면 한 줄로 알린다(`<폴더> 머지: 가정 <n>개, 둔 위험 <n>개, 확인 안 한 것 <n>개`). report.md의 절마다 줄 수를 센다.
- `/queue`가 맡긴 폴더 세션이면 머지한 PR 번호나 `Stopped:` 줄을 한 줄로 알리고 끝낸다. 다음 폴더는 `/queue` 세션이 꺼낸다.

## 걸렸을 때

사람을 부르지 않는다. 고칠 수 있는 것은 고치고 1부터 다시 검사한다. 고친 횟수는 맨 위 층 report.md Changes의 `- ship:` 줄 수로 센다(대화 기억으로 세지 않는다). **두 줄이 된 뒤에도 FAIL이 남으면** "멈출 때"로 간다.

**고치는 것** (그 층을 받고 `gh stack checkout work/$ARGUMENTS/<층>` → 고침 → `gh stack rebase --upstack` → `gh stack push` → CI 기다림)

| 검사 | 고치는 법 |
| --- | --- |
| 1 CI 빨강 | 실패한 테스트의 출력을 읽고 **구현만** 고친다(`fix(<모듈>): …`). 테스트가 흔들려 실패했으면(같은 커밋에서 다시 돌려 통과) 한 번 다시 돌린다 |
| 3 고치면 안 되는 곳 | 그 변경을 되돌리는 커밋을 더한다. spec `Dependencies:`에 없는 의존성이면 의존성 없이 구현한다 |
| 6 Review focus 모양 | 정해지지 않은 줄을 빼거나 빠진 줄을 틀대로 더한다. 값은 바꾸지 않는다 |

**고치지 않고 바로 "멈출 때"로**

- 검사 2(테스트 커밋 뒤 테스트를 고쳤다): 커밋마다 보는 검사라 뒤에 되돌리는 커밋을 더해도 남는다. 이력을 다시 쓰는 것은 `/build` 이어 가기의 몫이다.
- 검사 5(마이그레이션): spec의 데이터 변경을 바꾸는 판단이라 `/design`의 몫이다.
- 검사 6의 값: `Unfixed high`나 `Changed expectations`가 none이 아니거나, report.md에 `High` + `kept`가 있다.
- 검사 V(Verify 테스트 없음): 지금 더하면 구현 전 실패(red)를 확인하지 못한다. 실패면 1처럼 고친다.
- 검사 red(구현 전에도 통과): red 판정은 층의 첫 `test(` 커밋만 보므로 뒤에 더한 테스트로 고칠 수 없다.
- 맨 위 층 report.md `Stopped:`가 이미 none이 아니다(`/build`가 통과시킬 수 없다고 남긴 것).
- 0의 rebase 충돌, 종료 코드 2, 스크립트가 틀렸다고 보일 때(`Stopped: ship: 스크립트 의심 검사 <번호> <무엇>`). 스크립트 의심이면 Read first에 FAIL 줄 그대로와, 왜 틀렸다고 보는지(실제로 돈 테스트 이름, CI 결과 등 근거)를 적는다. `/queue`가 이것으로 스크립트를 고친다.

- **넘지 않는 선**: 판정 줄, 채점 파일(`scripts/ship_check.py` 맨 위 목록), report.md Not tested, 이 폴더의 intent·spec·plan은 고치지 않는다. 고친 커밋도 똑같이 검사받는다.
- 고친 것은 **맨 위 층** report.md Changes에 `- ship: 검사 <번호> <무엇을 고쳤나>`로 한 줄씩 더한다(아래 층 report를 고치면 rebase가 부딪힌다).

## 멈출 때

머지하지 않는다. 사람을 기다리지 않는다.

- 남은 FAIL 줄(층, 검사 번호, 파일·줄)과 고쳐 본 것을 report.md Read first에 적는다.
- report.md 맨 위 `Stopped:` 줄을 `ship: PR #<번호> 검사 <번호>`로 바꿔 맨 위 층에 커밋하고 푸시한다. `/queue`가 이 줄을 보고 다시 꺼내지 않고, 사람은 몰아 보기에서 본다(`docs/work/README.md` "몰아 보기").
- `PushNotification` 도구가 있으면 한 줄로 알린다(`<폴더> /ship 멈춤: PR #<번호> 검사 <번호>`).
- Linear 도구가 있고 spec에 `linear:` 이슈가 있으면 `결정 필요` 라벨을 붙이고 `Stopped:` 줄을 댓글로 남긴다. 상태는 In Review 그대로 둔다.
- `/queue`가 맡긴 폴더 세션이면 머지한 PR 번호나 `Stopped:` 줄을 한 줄로 알리고 끝낸다. 다음 폴더는 `/queue` 세션이 꺼낸다.

## 하지 않는 것

- "걸렸을 때"의 표 밖으로 고치지 않는다. 판정 줄과 채점 파일은 어떤 이유로도 고치지 않는다.
- 스크립트를 고치거나 다른 검사로 대신하지 않는다. 스크립트가 틀렸다고 보이면 "멈출 때"로 간다.
- CI가 실패하거나 끝나지 않은 PR을 머지하지 않는다.
- 이 스택 밖의 PR을 머지하지 않는다. 그 밖의 푸시·머지 규칙은 `docs/dev/git.md` "PR".
