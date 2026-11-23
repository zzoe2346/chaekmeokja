---
name: build
description: /slice가 쓴 plan.md를 읽고, Units를 위에서부터 하나씩 구현한다. 단위마다 테스트 먼저 → 구현 → 확인 → 리뷰 두 갈래 → 커밋으로 스택 층 하나를 쌓고, 끝나면 스택 전체를 PR로 올린다. 테스트는 구현을 모르는 서브에이전트가 쓴다. 끝나면 /ship으로 이어 간다. 모호한 것은 가정하고 report.md에 적은 뒤 이어 간다.
argument-hint: "<작업 폴더 이름, 예: 2026-11-05-user-settings>"
disable-model-invocation: true
---

# /build $ARGUMENTS

`docs/work/$ARGUMENTS/plan.md`의 Units를 위에서부터 구현해 스택 PR로 올린다. 사람은 `/design`에서 intent와 위험 결정을 정했고, 나머지 spec과 Verify는 `/design`이, plan은 `/slice`가 남겼다. 사람을 부르지 않는다. 모호한 것은 가정하고, 리뷰가 찾은 위험은 고칠지 둘지 네가 정한다. 정한 것과 못 한 것을 `docs/work/$ARGUMENTS/report.md`에 적는다. 사람은 머지된 뒤 이 파일을 보고 뒤집을 것을 고른다. 되돌리기 어려운 것은 `/ship`의 기계 검사가 막는다. 스택 명령은 `gh-stack` 스킬을 따른다(대화형 화면이 뜨지 않게 `--auto`, `--yes`, `--json`).

## 0. 시작 조건

하나라도 아니면 시작하지 않고, 무엇이 빠졌는지 보여 준다.

- `docs/work/$ARGUMENTS/`에 `intent.md`, `spec.md`, `plan.md`가 있다. 브랜치 `work/$ARGUMENTS/docs`에 커밋돼 있다.
- 작업 트리가 깨끗하다. `main`이 최신이고, docs 브랜치가 `main` 위에 있다(아니면 `git rebase origin/main`).
- `cd server && ./gradlew test`가 Docker와 함께 통과한다. ios 폴더면 `ios/CLAUDE.md`의 명령 절의 테스트 명령이 이 Mac에서 통과한다(Xcode, 시뮬레이터).
- plan의 Current state에 적은 "먼저 머지돼야 하는 PR"이 머지됐다. `먼저 머지: 고칠 머지된 테스트 <파일>`이고 PR이 아직 없으면, 그 테스트의 준비 줄만 새 동작에 맞게 고치는 폴더 없는 PR을 `fix/<이름>` 브랜치로 열고(판정 줄은 그대로, 바꿔야 하면 사람에게) report.md에 `Stopped: build: 먼저 머지할 PR #<번호>`를 남긴 뒤 멈춘다. 머지되면 `/build` 이어 가기.

## 1. 읽기

- 작업 폴더의 파일 전부(intent, spec, plan, report). plan의 Current state, Shape, Verify, Units, Deferred.
- 고칠 폴더의 `CLAUDE.md`, `docs/dev/testing.md`, `docs/common/architecture.md` "모듈 경계", `docs/dev/risk.md`.
- 그 밖은 필요할 때 읽는다. plan에 없는 큰 탐색이 필요했으면 plan이 모자랐던 것이니 report.md Changes에 적는다.

## 2. 스택 시작

- **이어 가기부터 본다.** `git branch -a --list 'work/$ARGUMENTS/*'`에 단위 층이 이미 있으면(끊겼다가 다시 부른 경우, `/ship`이 멈춘 경우) init하지 않는다. `gh stack checkout work/$ARGUMENTS/docs`로 받고 `git rebase origin/main`이 아니라 `gh stack rebase`로 맞춘다. 층 이름은 plan의 `Branch:`라 단위와 바로 이어진다. 맨 위 층에 `test(` 커밋만 있고 `feat(` 커밋이 없으면 그 단위의 3.4(구현)부터, 둘 다 있으면 다음 단위부터. `/ship`이 멈춰 다시 불렸으면 report.md `Stopped:`의 층과 검사부터 고친다. 이어 가면 `Stopped:`를 `none`으로 되돌린다.
- rebase 뒤 이 스택의 새 마이그레이션 번호가 main의 마지막 이하면, 그 파일을 만든 층에서 번호를 올린다(머지 전 파일이라 된다).
- 처음이면 docs 브랜치를 스택의 맨 아래로 삼는다: `gh stack init work/$ARGUMENTS/docs`(이미 있는 브랜치를 그대로 쓴다).

스택 명령은 이것만 쓴다(대화형 화면이 뜨지 않게): `gh stack init <브랜치>`, `gh stack add <브랜치>`, `gh stack view --json`, `gh stack checkout <브랜치>`, `gh stack rebase`, `gh stack push`, `gh stack submit --auto --open`. 강제 푸시(`git push -f`)는 하지 않는다.

## 3. 단위마다 (Units 위에서부터)

1. **층 만들기**: `gh stack add work/$ARGUMENTS/<plan의 Branch>`.
2. **테스트 먼저 (서브에이전트)**: 아래 "테스트 쓰기"대로 `test-writer`에게 이 단위의 테스트를 맡긴다. 돌아오면 테스트를 돌려 **실패하는 것을 보고**, 그 출력을 남긴다. 구현 없이 통과하는 테스트가 있으면, spec에서 그 V 줄 끝에 `(지금도 맞음: …)`이 있으면 다시 맡기지 않고 그 이유를 report.md Not tested에 옮긴다. 표시가 없으면 이유를 붙여 그 서브에이전트에게 다시 맡긴다. 그래도 통과하면(앞 단위가 이미 만든 동작 등) 그 V 번호와 이유를 report.md Not tested에 적고 이어 간다(`/ship`의 구현 전 실패 검사가 이 줄을 본다).
3. **테스트 커밋**: `test(<모듈>): <무엇> (<ID>)`. 이 커밋이 이 층의 채점 기준이고, 테스트 폴더 밖은 넣지 않는다(`server/src/test/`, iOS는 `ios/ChaekmeokjaTests/`와 `ios/Packages/*/Tests/`, 워커는 `worker/tests/`). 테스트 타깃을 프로젝트에 붙이는 것(`project.pbxproj`)은 구현 커밋에 넣는다. 그 전에는 빌드가 안 되고, 구현 전 실패 검사는 그것도 실패로 친다. 이 뒤 구현 커밋은 있던 테스트 파일을 건드리지 않는다(`/ship` 검사 2, 새 테스트 파일은 된다).
4. **구현**: 테스트를 통과할 만큼만. plan의 Shape와 Touches를 따른다. 고친 폴더의 `CLAUDE.md`를 따른다. **테스트 파일은 고치지 않는다.** 판정 줄을 바꾸지 않고 준비만 고칠 길은 아래 "준비 고치기" 하나다(`/ship` 검사 2). 구현이 맞는데 테스트 준비(로그인, 시계, 데이터 넣기) 때문에 실패하면 아래 "준비 고치기"대로 한다. spec에 답이 없어 네가 정한 것(기본값, 범위 밖으로 뺀 것, 두 요구가 부딪힐 때 고른 해석)은 report.md Assumptions에 한 줄씩 더한다. 위험(risk.md)에 걸린 가정이면 줄 끝에 `(위험: <이름>)`을 붙인다.
5. **확인**: plan의 Verify(단위별 명령, 그다음 전체 `./gradlew test`). 모듈 경계 검사(`ModularityTest`, `ArchitectureRulesTest`)도 여기서 같이 돈다. ios 폴더면 `ios/CLAUDE.md`의 명령 절의 포맷 검사와 테스트 명령(그 절의 멈춤 대비와 `-derivedDataPath`대로). worker 폴더면 `worker/`에서 `uv run ruff check . && uv run ruff format --check .`와 `uv run pytest`. 출력을 남긴다.
6. **리뷰 두 갈래**: 아래 "리뷰"대로 `done-reviewer`와 `risk-reviewer`를 동시에 돌린다.
7. **고치기**: 리뷰의 "높음"은 고치고 5부터 다시 한다. 다시 하는 리뷰는 한 번뿐이다. 그 리뷰에서 나온 새 지적은 고치지 않고 아래 기준대로 report.md에 적는다. 고칠 수 없는 "높음"은 PR 본문 `- Unfixed high:`에 적는다(`/ship` 검사 6이 고치지 않고 멈춘다). "중간"과 "Verify 밖" 위험은 고칠지 둘지 네가 정한다. 틀리면 500·데이터가 어긋나는 것은 고치고, 테스트만 없거나 결과가 같은 것은 둔다. "낮음"은 남기기만 한다. 정한 것은 고친 것까지 모두 report.md Risk decisions에 한 줄씩(`Severity`는 리뷰 등급 `High`·`Medium`·`Low`, `fixed`/`kept`와 이유). `High`를 `kept`로 적으면 `/ship`이 멈춘다. 리뷰 두 갈래의 답은 원문 그대로 PR 댓글로 남긴다(`gh pr comment`, 올린 뒤 4에서). 테스트가 모자라다는 지적이면 테스트 서브에이전트에게 더하게 하고 `test(<모듈>): <무엇> (<ID>)` 커밋으로 따로 남긴다.
8. **report.md**: 이 층에서 생긴 줄을 더한다. plan과 달라진 것(Touches 밖을 고친 것 포함)은 Changes, 리뷰 ①의 "확인하지 않는 것"은 Not tested, 리뷰 지적과 위험은 Risk decisions. Assumptions·Changes·Not tested 줄은 `<단위>:`로 시작한다. 사람이 뒤집을 만한 것(앱이 보는 동작이 spec과 달라진 것, `kept`한 위험 중 큰 것)은 Read first에도 한 줄 올린다(다섯 줄까지). 파일이 없으면 `docs/work/templates/report.md`로 만든다. 이 층의 커밋에 넣는다.
9. **구현 커밋**: `feat(<모듈>): <무엇> (<ID>)`.
10. 다음 단위로.

## 테스트 쓰기

`test-writer` 서브에이전트(`.claude/agents/test-writer.md`)를 새로 하나 띄운다. 구현을 보기 전에 쓰게 해서, 테스트가 구현을 따라 하지 않게 한다. 이 대화의 맥락은 넘기지 않는다.

- 넘길 것: 작업 폴더 이름, intent, spec(특히 이 단위의 Verify 줄), plan의 이 단위, 같은 기능의 기존 테스트 경로
- ios·worker 폴더면 테스트가 부를 공개 이름도 넘긴다: plan Interface의 타입·메서드·돌려받는 속성, 그리고 이미 있는 타입은 **실제 init·함수 선언 줄을 읽어 그대로**(인자 순서, 기본값). 넘긴 줄과 다른 모양으로 부르는 테스트는 다시 맡긴다.
- 넘기지 않을 것: 이 단위의 구현 계획을 넘는 설명
- Verify 줄이 모호하다고 답하면, 그 줄을 spec의 다른 부분과 가장 잘 맞게 읽은 해석을 정해 다시 맡기고 report.md Assumptions에 적는다.
- Verify ID가 없는 옛 형식 spec이면 plan의 Tests를 넘기고, `@DisplayName`(Swift는 `@Test("…")`)은 `"<기능 ID> <상황> → <기대>"`로 쓰게 한다.

## 준비 고치기

테스트가 구현이 아니라 준비 때문에 실패할 때만. 테스트를 쓴 `test-writer`(없으면 새로)에게 "준비 고치기"와 실패 출력을 넘긴다.

- 커밋은 따로: `test(<모듈>): <무엇> 준비 고침 (<ID>)`. 한 층에 한 번. 두 번째가 필요하면 "막혔을 때"의 "통과시킬 수 없으면"으로 간다.
- report.md Changes에 무엇을 왜 고쳤는지, PR 본문 `Changed expectations: none` 아래에 `  - Changed setup: <한 줄>`.
- 서브에이전트가 "판정 줄을 바꿔야 한다"고 답하면 "막혔을 때"대로 한다.

## 리뷰

`done-reviewer`와 `risk-reviewer`(`.claude/agents/`)를 동시에 띄운다. 서로의 결과와 이 대화의 맥락은 넘기지 않는다. 등급 기준과 답하는 꼴은 각 정의에 있다.

- **① `done-reviewer`**: 이 층의 diff 명령(`git diff <아래> <층>`), intent의 이 단위 Done when, spec, plan의 이 단위
- **② `risk-reviewer`**: 이 층의 diff 명령, spec의 Verify

②의 `Verify 밖` 위험은 3의 7대로 정하고 report.md Risk decisions에 적는다. ①의 `Scope:`는 PR 본문 Scope의 재료가 되고, `Not tested:`는 report.md Not tested에 옮긴다. 두 답의 원문은 PR 댓글로 남긴다(4).

## 회고

모든 단위가 끝나면, 올리기 전에 이 스택에서 지적된 것을 돌아본다. 리뷰 지적(고친 것 포함), 막혔던 것, report.md의 Risk decisions·Read first 중 다른 기능에서도 다시 날 수 있는 종류를 `docs/dev/lessons.md`에 한 줄씩 더하고 맨 위 층에 커밋한다(`docs(tooling): <폴더> 회고`). 이 기능에서만 날 일은 적지 않는다. 어떻게 막을지는 정하지 않는다.

## 4. 올리기

- 회고가 끝나면 `gh stack submit --auto --open`으로 스택 전체를 올린다.
- 층마다 PR 제목과 본문을 고친다(`gh pr edit`). 제목은 커밋 형식(`docs/dev/git.md` "커밋 메시지"). 본문은 `.github/pull_request_template.md`를 절마다 주석대로 채운다. 템플릿에 없는 것만 여기 적는다.
  - **Why**의 재료는 plan의 Shape·Rejected
  - **Evidence**는 2의 구현 전 실패 출력과 5의 통과 출력
  - **Review focus**에 이 층에서 고치지 않은 "높음"이 있으면 그대로 적는다(`/ship` 검사 6)
  - **Linear** 줄은 spec의 `linear:`에서: 맨 위 층은 `Fixes SEO-<n>`, 아래 층은 `Part of SEO-<n>`. `none`이면 줄을 지운다
- 맨 아래 docs 층 PR 본문은 "intent·spec·plan. intent와 위험 결정은 `/design`에서 사람이, 나머지 spec과 Verify는 `/design`, plan은 `/slice`"과 plan의 Units 목록.
- PR 번호가 생겼으니 맨 위 층에 `docs/dev/roadmap.md`의 그 기능 줄 상태 칸을 `완료 #<첫 PR>~#<마지막 PR>`로(스택은 한꺼번에 머지되므로 머지 전에 "완료"로 적는다. 기능의 일부만 했으면 `<ID 묶음> 완료 #…, <남은 것> 남음`), report.md의 스택 줄을 고쳐 커밋하고 푸시한다(`docs(<도메인>): 로드맵에 #<번호> 반영`).
- 층마다 리뷰 두 갈래의 답을 PR 댓글로 남긴다(7).
- Linear 도구가 있고 spec에 `linear:` 이슈가 있으면 상태를 In Review로 바꾼다.

## 5. 끝

보여 줄 것:

- **층 목록**: 아래 층부터 PR 번호, 한 줄 설명, Risk, Risk decisions의 `kept` 수
- report.md의 줄 수(가정 n개, 바꾼 것 n개, 둔 위험 n개, 확인 안 한 것 n개)와 Deferred

이어서 `.claude/skills/ship/SKILL.md`를 읽고 `$ARGUMENTS` 자리에 이 폴더 이름을 넣어 그대로 한다. 사람의 말을 기다리지 않는다.

## 막혔을 때

사람을 부르지 않는다.

- **판단이 필요하면** (이유가 무엇이든): spec에 가장 가까운 쪽으로 하고 report.md에 적은 뒤 이어 간다.
- **통과시킬 수 없으면** (준비를 고쳐도 계속 실패하거나 기대값이 틀려 보이면): 테스트는 그대로 두고 이 층까지를 실패한 채로 커밋한다. 시도한 것과 이유를 Read first에 적고, report.md `Stopped:`를 `build: 통과시킬 수 없음 <층>`으로 바꿔 이 층에 넣는다. 다음 단위로 가지 않고 4로 가서 올린다. `/ship`은 이 줄을 보고 구현을 고치지 않고 멈춘다.
- **시작 조건(0)에서 멈추면**: 무엇이 빠졌는지 보여 주고, report.md `Stopped:`를 `build 시작 조건: <무엇>`으로 docs 브랜치에 커밋한다. `/queue`가 이 줄을 보고 다시 꺼내지 않는다.
- **spec이 "하지 않는 것"과 부딪히면**(기존 칼럼을 바꾸는 마이그레이션 등): 구현하지 않고 위 "통과시킬 수 없으면"처럼 이 단위까지 올린 뒤 Read first에 적는다. spec을 바꾸는 일은 `/design`이다.

중간에 끊겼으면 다시 `/build $ARGUMENTS`를 부른다. 2의 "이어 가기"로 시작한다.

## 하지 않는 것

- 테스트를 통과시키려고 테스트의 기대값을 바꾸거나, 테스트를 지우거나 끄지 않는다. 기대값이 틀렸다고 보이면 "막혔을 때"대로 한다.
- 모듈 경계 검사를 통과하려고 내부 타입을 공개로 옮기기만 하거나, 검사 규칙을 고치지 않는다.
- intent, spec, plan을 고치지 않는다. 달라진 것은 report.md에 적는다.
- 기존 테이블·칼럼을 바꾸거나 지우는 마이그레이션을 쓰지 않는다(더하는 것만). 필요하면 Read first에 적는다.
- 머지하지 않는다(머지는 `/ship`). 푸시·머지 규칙은 `docs/dev/git.md` "PR".
