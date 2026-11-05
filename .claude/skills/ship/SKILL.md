---
name: ship
description: /build가 올린 스택 PR을 검사하고, 통과하면 머지한다. CI, Verify마다 테스트가 있는지, 테스트 커밋 뒤에 테스트를 고치지 않았는지, 사람이 볼 곳이 있는지를 기계적으로 본다. 하나라도 걸리면 머지하지 않고 그 층과 이유만 보여 준다.
argument-hint: "<작업 폴더 이름, 예: 2026-11-05-user-settings>"
disable-model-invocation: true
---

# /ship $ARGUMENTS

`work/$ARGUMENTS/*` 스택을 검사하고 머지한다. 사람은 `/design`에서 spec의 Verify를 이미 승인했다. 그래서 여기서는 코드를 판단하지 않고, **승인된 Verify가 그대로 테스트됐고 통과했는지**만 본다. 판단이 필요한 것이 보이면 머지하지 않고 사람을 부른다. 스택 명령은 `gh-stack` 스킬을 따른다(`--yes`, `--json`).

## 0. 시작 조건

하나라도 아니면 머지하지 않고, 무엇이 빠졌는지 보여 준다.

- 작업 트리가 깨끗하다. `gh stack checkout work/$ARGUMENTS/docs`로 스택을 받고 `gh stack view --json`으로 층과 PR 번호를 얻는다.
- 층마다 PR이 열려 있고 초안이 아니다.
- `docs/work/$ARGUMENTS/spec.md`의 Verify에 `V<번호>` 줄이 있다. 없으면 옛 형식이라 검사할 기준이 없으니 사람에게 넘긴다.

## 1. 층마다 검사 (아래 층부터)

`<아래>`는 바로 아래 층 브랜치(맨 아래 층은 `origin/main`), `<층>`은 이 층 브랜치다.

| # | 검사 | 어떻게 | 걸리면 |
| --- | --- | --- | --- |
| 1 | CI가 다 초록 | `gh pr checks <PR> --required --watch`로 끝날 때까지 기다린 뒤 본다 | 실패면 멈춘다 |
| 2 | 테스트의 판정을 고치거나 지우지 않았다 | 지운 줄을 두 번 본다. ① 아래 층까지 있던 테스트: `git diff -U0 <아래> <층> -- server/src/test \| grep -E '^-[^-]'`(이 층의 테스트 커밋이 아래 층 테스트를 지운 것도 잡힌다). ② 이 층에서 쓴 테스트: 이 층의 첫 `test(` 커밋을 `<T>`라 하고 `git diff -U0 <T> <층> -- server/src/test \| grep -E '^-[^-]'`. 테스트 커밋이 없는 층(docs, 정리)은 ①만. 지운 줄에 단언(`assert`, `expect`, `isEqualTo`, `status()` 같은 확인), `@DisplayName`, `@Test`, 요청 입력·기대값 리터럴이 있으면 걸린다. 준비 줄(로그인, 시계, 데이터 넣기, 도우미, 주석, `docs/dev/testing.md` "Changing tests after the test commit")만 지웠으면 통과하고 끝에 "Changed setup"으로 보여 준다 | 지운 줄을 보여 주고 멈춘다 |
| 3 | 채점하는 쪽을 건드리지 않았다 | ① `git diff --name-only <아래> <층>`에 `.github/`, `.claude/`, `server/build.gradle.kts`, `server/settings.gradle.kts`, 테스트 쪽 채점 파일(`server/src/test/java/com/chaekmeokja/`의 `ArchitectureRulesTest.java`, `ModularityTest.java`, `TestcontainersConfiguration.java`, `common/error/ErrorCodeDocTest.java`)이 없다. ② 공통 도우미 `server/src/test/java/com/chaekmeokja/acceptance/support/`는 더하기만 된다: `git diff --name-only --diff-filter=DR <아래> <층> -- <support>`가 비어 있고, `git diff -U0 <아래> <층> -- <support> \| grep -E '^-[^-]'`에 주석이 아닌 줄이 없다(새 파일·새 메서드는 되고, 있던 코드를 바꾸거나 지우면 걸린다) | 그 파일의 diff를 보여 주고 멈춘다 |
| 4 | CI가 없는 곳을 건드리지 않았다 | 같은 목록에 `worker/`, `ios/`가 없다 | 멈춘다 |
| 5 | 머지된 마이그레이션을 고치지 않았다 | `git diff --name-only --diff-filter=MDR <아래> <층> -- server/src/main/resources/db/migration`이 비어 있다 | 멈춘다 |
| 6 | 고치지 않은 "높음"이 없다 | PR 본문 Review focus에 `Reversible`·`Risk decisions`·`Changed expectations`(`Changed setup:` 포함) 말고 다른 불릿이 없고(그 불릿이 고치지 않은 "높음"이다), Changed expectations가 none이다(`Changed setup:`은 된다). 위험 판단(report.md Risk decisions)으로는 멈추지 않는다 | 그 줄을 그대로 보여 주고 멈춘다 |

## 2. 스택 전체 검사

- **Verify가 다 테스트됐다**: spec의 Verify ID를 모두 모은다. `git diff origin/main <맨 위 층> -- server/src/test`의 더한 줄 중 `@DisplayName`에 ID마다 `" V<번호> "`가 있어야 한다. 없는 ID가 있으면 이름을 대고 멈춘다.
- plan의 App-only(서버 테스트로 확인할 수 없는 것)는 검사하지 않는다. 끝에 목록으로만 보여 준다.

## 3. 머지

모든 검사를 통과했을 때만.

- 대조표를 먼저 보여 준다. Verify ID마다 `V<번호> — 테스트 이름 — 층(PR 번호)` 한 줄. PR 본문의 Verify 칸에서 가져온다.
- 그 아래 `docs/work/$ARGUMENTS/report.md`의 Read first와 Risk decisions를 보여 준다. 이것 때문에 멈추지는 않는다. 사람은 머지된 뒤 이 파일을 보고 뒤집을 것을 `/design`이나 `fix/…` PR로 넘긴다.
- `gh stack merge <맨 위 PR> --yes --squash`. 스택 전체가 한 번에 머지되거나 하나도 머지되지 않는다.
- `git switch main && git pull`로 받고, PR이 모두 merged인지 `gh pr view <PR> --json state`로 확인한다.

## 4. 끝

보여 줄 것:

- 머지한 PR 번호와 한 줄 설명(아래 층부터)
- plan의 App-only, Deferred, report.md Read first
- 이 기능으로 로드맵에서 함께 써 볼 수 있는 기능 묶음이 끝났으면 "묶음 끝 점검(시나리오 테스트, 부하, QA)을 할 때"라고 한 줄
- `PushNotification` 도구가 있으면 한 줄로 알린다(`<폴더> 머지: 가정 <n>개, 둔 위험 <n>개, 확인 안 한 것 <n>개`). report.md의 절마다 줄 수를 센다.
- `/queue`에서 불렸으면 `/queue`의 다음 차례로 돌아간다.

## 멈출 때

머지하지 않고 아래만 보여 준다.

- 걸린 층(PR 번호)과 검사 번호, 걸린 줄이나 파일
- 사람이 볼 것: 6번이면 그 "높음" 줄의 `파일:줄`과 이유. 코드 전체가 아니라 그 줄만
- 고르는 길: "그대로 머지"(사람이 채팅으로 말하면 3으로 간다), "`/build $ARGUMENTS`로 고치기"
- `PushNotification` 도구가 있으면 한 줄로 알린다(`<폴더> /ship 멈춤: PR #<번호> 검사 <번호>`).

## 하지 않는 것

- 검사를 통과시키려고 코드, 테스트, PR 본문을 고치지 않는다. `/ship`은 읽고 머지만 한다.
- CI가 실패하거나 끝나지 않은 PR을 머지하지 않는다.
- 이 스택 밖의 PR을 머지하지 않는다. 그 밖의 푸시·머지 규칙은 `docs/dev/git.md` "PR".
