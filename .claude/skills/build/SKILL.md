---
name: build
description: /slice로 승인된 plan.md를 읽고, Units를 위에서부터 하나씩 구현한다. 단위마다 테스트 먼저 → 구현 → 확인 → 리뷰 두 갈래 → 커밋으로 스택 층 하나를 쌓고, 끝나면 스택 전체를 PR로 올린다. 테스트는 구현을 모르는 서브에이전트가 쓴다. 끝나면 /ship으로 이어 간다. 모호한 것은 가정하고 report.md에 적은 뒤 이어 간다.
argument-hint: "<작업 폴더 이름, 예: 2026-11-05-user-settings>"
disable-model-invocation: true
---

# /build $ARGUMENTS

`docs/work/$ARGUMENTS/plan.md`의 Units를 위에서부터 구현해 스택 PR로 올린다. 사람은 `/design`에서 intent·spec과 Verify를 승인했고, plan은 `/slice`가 남겼다. 사람을 부르지 않는다. 모호한 것은 가정하고, 정한 것과 못 한 것을 `docs/work/$ARGUMENTS/report.md`에 적는다. 사람은 머지된 뒤 이 파일을 본다. 되돌리기 어려운 것은 `/ship`의 기계 검사가 막는다. 스택 명령은 `gh-stack` 스킬을 따른다(대화형 화면이 뜨지 않게 `--auto`, `--yes`, `--json`).

## 0. 시작 조건

하나라도 아니면 시작하지 않고, 무엇이 빠졌는지 보여 준다.

- `docs/work/$ARGUMENTS/`에 `intent.md`, `spec.md`, `plan.md`가 있다. 브랜치 `work/$ARGUMENTS/docs`에 커밋돼 있다.
- 작업 트리가 깨끗하다. `main`이 최신이고, docs 브랜치가 `main` 위에 있다(아니면 `git rebase origin/main`).
- `cd server && ./gradlew test`가 Docker와 함께 통과한다.
- plan의 Current state에 적은 "먼저 머지돼야 하는 PR"이 머지됐다.

## 1. 읽기

- 작업 폴더의 파일 전부(intent, spec, plan, report). plan의 Current state, Shape, Verify, Units, Deferred.
- 고칠 폴더의 `CLAUDE.md`(서버면 `server/CLAUDE.md` "테스트"), `docs/common/architecture.md` "모듈 경계", `docs/dev/risk.md`.
- 그 밖은 필요할 때 읽는다. plan에 없는 큰 탐색이 필요했으면 plan이 모자랐던 것이니 report.md Changes에 적는다.

## 2. 스택 시작

- docs 브랜치를 스택의 맨 아래로 삼는다: `gh stack init work/$ARGUMENTS/docs`(이미 있는 브랜치를 그대로 쓴다).
- 이미 스택이 있으면(중간에 끊겼다가 다시 부른 경우) `gh stack view`로 어디까지 했는지 보고, 다음 단위부터 이어 간다.

## 3. 단위마다 (Units 위에서부터)

1. **층 만들기**: `gh stack add work/$ARGUMENTS/<단위 이름>`. 단위 이름은 단위 제목을 짧은 영어 kebab-case로(`review-notification`).
2. **테스트 먼저 (서브에이전트)**: 아래 "테스트 쓰기"대로 새 서브에이전트에게 이 단위의 테스트를 맡긴다. 돌아오면 테스트를 돌려 **실패하는 것을 보고**, 그 출력을 남긴다. 구현 없이 통과하는 테스트가 있으면 이유를 붙여 그 서브에이전트에게 다시 맡긴다.
3. **테스트 커밋**: `test(<모듈>): <무엇> (<ID>)`. 이 커밋이 이 층의 채점 기준이다.
4. **구현**: 테스트를 통과할 만큼만. plan의 Shape와 Touches를 따른다. 고친 폴더의 `CLAUDE.md`를 따른다. **테스트 커밋에 있던 테스트 코드는 고치거나 지우지 않는다**(더하는 것은 된다). `/ship`이 diff로 검사한다. spec에 답이 없어 네가 정한 것(기본값, 범위 밖으로 뺀 것, 두 요구가 부딪힐 때 고른 해석)은 report.md Assumptions에 한 줄씩 더한다. 위험(risk.md)에 걸린 가정이면 줄 끝에 `(위험: <이름>)`을 붙인다.
5. **확인**: plan의 Verify(단위별 명령, 그다음 전체 `./gradlew test`). 모듈 경계 검사(`ModularityTest`, `ArchitectureRulesTest`)도 여기서 같이 돈다. 출력을 남긴다.
6. **리뷰 두 갈래**: 아래 "리뷰"대로 새 서브에이전트 둘을 동시에 돌린다. 이 층의 diff만 넘기고, 이 대화의 맥락은 넘기지 않는다.
7. **고치기**: 리뷰의 "높음"은 고치고 5부터 다시 한다. "중간"은 고치거나, 고치지 않는 이유를 PR 본문에 남긴다. "낮음"은 남기기만 한다. 테스트가 모자라다는 지적이면 테스트 서브에이전트에게 더하게 하고 `test:` 커밋으로 따로 남긴다. 같은 종류의 지적이 이 스택에서 두 번째로 나왔거나 `docs/dev/lessons.md`에 이미 있는 종류면, lessons.md에 한 줄 더해 이 층에 커밋한다.
8. **report.md**: 이 층에서 생긴 줄을 더한다. plan과 달라진 것(Touches 밖을 고친 것 포함)은 Changes, 리뷰 ①의 "확인하지 않는 것"은 Not tested, 고치지 않은 리뷰 지적은 Left over. 줄마다 `<단위>:`로 시작한다. 파일이 없으면 `/slice` 스킬의 report.md 틀로 만든다. 이 층의 커밋에 넣는다.
9. **구현 커밋**: `feat(<모듈>): <무엇> (<ID>)`.
10. 다음 단위로.

## 테스트 쓰기

새 서브에이전트 하나. 구현을 보기 전에 쓰게 해서, 테스트가 구현을 따라 하지 않게 한다. 이 대화의 맥락은 넘기지 않는다.

- 넘길 것: intent, spec(특히 이 단위의 Verify 줄), plan의 이 단위, `server/CLAUDE.md` "테스트", `acceptance/support/`와 같은 기능의 기존 테스트
- 넘기지 않을 것: 이 단위의 구현 계획을 넘는 설명, 구현 코드(아직 없다)
  > 이 단위의 Verify 줄마다 테스트를 써라. 인수 테스트는 HTTP 입구로(`acceptance/<기능>/`), `@DisplayName`은 `"<기능 ID> <Verify ID> <상황> → <기대>"`. 기대값은 Verify 줄의 고정값을 그대로 쓴다. 대조군과 짝인 줄은 한 테스트 안에서 둘 다 확인한다. 구현에 쓸 클래스를 지어내 import하지 말고 HTTP와 DB로만 확인해라. Verify 줄이 모호하거나 서로 어긋나면 쓰지 말고 그렇다고 답해라.

서브에이전트가 Verify가 모호하다고 답하면, 그 줄을 spec의 다른 부분과 가장 잘 맞게 읽은 해석을 정해 다시 맡기고 report.md Assumptions에 적는다. Verify ID가 없는 옛 형식 spec이면 plan의 Tests를 넘기고, `@DisplayName`은 `"<기능 ID> <상황> → <기대>"`로 쓴다.

## 리뷰

서브에이전트 둘. 서로의 결과를 보지 않는다. 둘 다 "스타일(이름 취향, 포맷, 주석 문장)은 빼라"고 시킨다. 찾으라고 하면 늘 무언가 찾아내므로, 확실한 것만 `높음·중간·낮음`과 `파일:줄`로 받는다.

- **① spec 대조** (넘길 것: 이 층의 diff, intent의 이 단위 Done when, spec, plan의 이 단위)
  > 이 diff가 이 단위의 완료 기준을 다 채웠나? 빠진 것, 시키지 않았는데 한 것, 했지만 잘못 만든 것만 적어라. 테스트가 완료 기준을 실제로 확인하나(코드를 틀리게 바꾸면 실패하나, 기대값이 명세에서 왔나, 대조군 짝이 다 들어갔나)도 봐라. 끝에 이 테스트들이 확인하지 않는 것(틀려도 통과할 것)을 한두 줄 적어라. 스타일은 빼라.
- **② 위험·규칙** (넘길 것: 이 층의 diff, spec의 Verify, `docs/dev/risk.md`, 고친 폴더의 `CLAUDE.md`, `docs/common/architecture.md` "모듈 경계")
  > risk.md의 의심 신호에 걸린 줄마다 "물어볼 질문"에 답하고, 그 답을 확인하는 Verify ID와 테스트 이름을 대라. Verify에 없는 위험이면 "Verify 밖"이라고 적어라. CLAUDE.md 규칙과 모듈 경계를 어긴 곳을 적어라. 스타일은 빼라.

②에서 나온 "Verify 밖" 위험은 PR 본문 Review focus에 그대로 적는다. 하나라도 있으면 `/ship`이 그 층에서 멈추고 사람을 부른다. ①에서 나온 "일부러 안 한 것"은 Scope의 재료가 되고, "확인하지 않는 것"은 report.md Not tested에 옮긴다.

## 4. 올리기

- 모든 단위가 끝나면 `gh stack submit --auto --open`으로 스택 전체를 올린다.
- 층마다 PR 제목과 본문을 고친다(`gh pr edit`). 제목은 커밋 형식(`feat(<모듈>): <무엇> (<ID>)`), 명령형 한 문장. 본문은 `.github/pull_request_template.md`를 채우고, 안내 주석은 지운다. 40줄 안쪽.
  - **Stack 줄**: 몇 번째 층인지, plan의 Units 번호, Done when의 ID
  - **Why**: 이 단위가 무엇을 동작하게 하나, 이 방법을 고른 이유와 약점(plan의 Shape·Rejected에서)
  - **What changed**: 1~3불릿이나 가장 작은 그림 하나. 파일별 목록은 쓰지 않는다
  - **Evidence**: 테스트가 구현 전에 실패한 출력 → 통과한 출력, Verify 출력
  - **Verify**: 이 층의 Verify ID마다 `V<번호> — 테스트 이름 — 넣은 것 / 확인한 것` 한 줄
  - **Review focus**: Reversible(마이그레이션·API 계약·삭제가 있으면 no와 이유), 리뷰 ②의 "Verify 밖" 위험(없으면 none), Changed expectations(없어야 정상), 고치지 않은 리뷰 지적과 이유. 가정과 확인하지 않는 것은 report.md에 있으니 여기 다시 쓰지 않는다
  - **Scope**: Not in this PR(다음 층, Deferred), Out of scope changes(Touches 밖을 고쳤으면 이유)
- 맨 아래 docs 층 PR 본문은 "intent·spec·plan. intent·spec과 Verify는 `/design`에서 승인됨, plan은 `/slice`"과 plan의 Units 목록.
- PR 번호가 생겼으니 맨 위 층에 `docs/dev/roadmap.md`의 그 기능 줄 상태 칸과 report.md의 스택 줄을 고쳐 커밋하고 푸시한다(`docs(<도메인>): 로드맵에 #<번호> 반영`). 스택이 머지되면 로드맵도 같이 맞게 된다.

## 5. 끝

보여 줄 것:

- **층 목록**: 아래 층부터 PR 번호, 한 줄 설명, Risk, "Verify 밖" 위험이 있는 층
- report.md의 줄 수(가정 n개, 바꾼 것 n개, 확인 안 한 것 n개, 남은 것 n개)와 Deferred

이어서 `.claude/skills/ship/SKILL.md`를 읽고 `$ARGUMENTS` 자리에 이 폴더 이름을 넣어 그대로 한다. 사람의 말을 기다리지 않는다.

## 막혔을 때

사람을 부르지 않는다. 기록을 남기고 기계 검사가 멈추게 둔다.

- **spec·plan에 답이 없거나 어긋난다**: spec에 가장 가까운 해석으로 정하고 Assumptions에 적는다.
- **같은 테스트를 세 번 고쳐도 통과하지 못한다**, 또는 **테스트의 기대값이 틀렸다고 보인다**: 테스트는 그대로 두고, 이 층까지를 실패한 채로 커밋한다. 시도한 것과 이유를 Left over에 적고 다음 단위로 가지 않는다. 4로 가서 올린다. CI가 빨가니 `/ship` 검사 1이 멈춘다.
- **리뷰 "높음"을 고칠 수 없다**: Left over와 PR 본문 Review focus에 적는다. `/ship` 검사 6이 멈춘다.
- **새 인프라나 코드 모양을 바꾸는 라이브러리가 필요해 보인다**: 쓰지 않고 할 수 있는 방법으로 하고, 쓰고 싶었던 것과 이유를 Left over에 적는다.

중간에 끊겼으면 다시 `/build $ARGUMENTS`를 부른다. 2의 "이어 가기"로 시작한다.

## 하지 않는 것

- 테스트를 통과시키려고 테스트의 기대값을 바꾸거나, 테스트를 지우거나 끄지 않는다. 기대값이 틀렸다고 보이면 "막혔을 때"대로 한다.
- 모듈 경계 검사를 통과하려고 내부 타입을 공개로 옮기기만 하거나, 검사 규칙을 고치지 않는다.
- intent, spec, plan을 고치지 않는다. 달라진 것은 report.md에 적는다.
- 기존 테이블·칼럼을 바꾸거나 지우는 마이그레이션을 쓰지 않는다(더하는 것만). 필요하면 Left over에 적는다.
- 테스트 커밋 뒤에 테스트 코드를 고치거나 지우지 않는다(더하는 것만 된다).
- 머지하지 않는다(머지는 `/ship`). 자동 머지를 켜지 않는다. `main`에 직접 푸시하지 않는다.
