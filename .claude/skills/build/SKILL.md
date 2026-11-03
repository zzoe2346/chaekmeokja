---
name: build
description: /slice로 승인된 plan.md를 읽고, Units를 위에서부터 하나씩 구현한다. 단위마다 테스트 먼저 → 구현 → 확인 → 리뷰 두 갈래 → 커밋으로 스택 층 하나를 쌓고, 끝나면 스택 전체를 PR로 올린다. 머지는 사람이 한다. 멈춤 조건에서만 사람을 부른다.
argument-hint: "<작업 폴더 이름, 예: 2026-11-05-user-settings>"
disable-model-invocation: true
---

# /build $ARGUMENTS

`docs/work/$ARGUMENTS/plan.md`의 Units를 위에서부터 구현해 스택 PR로 올린다. 사람은 이미 intent·spec(`/design`)과 plan(`/slice`)을 승인했다. 아래 "멈출 때"에 걸릴 때만 사람을 부른다. 스택 명령은 `gh-stack` 스킬을 따른다(대화형 화면이 뜨지 않게 `--auto`, `--yes`, `--json`).

## 0. 시작 조건

하나라도 아니면 시작하지 않고, 무엇이 빠졌는지 보여 준다.

- `docs/work/$ARGUMENTS/`에 `intent.md`, `spec.md`, `plan.md`가 있다. 브랜치 `work/$ARGUMENTS/docs`에 커밋돼 있다.
- 작업 트리가 깨끗하다. `main`이 최신이고, docs 브랜치가 `main` 위에 있다(아니면 `git rebase origin/main`).
- `cd server && ./gradlew test`가 Docker와 함께 통과한다.
- plan의 Current state에 적은 "먼저 머지돼야 하는 PR"이 머지됐다.

## 1. 읽기

- 작업 폴더의 세 파일 전부. plan의 Current state, Shape, Verify, Units, Deferred.
- 고칠 폴더의 `CLAUDE.md`(서버면 `server/CLAUDE.md` "테스트"), `docs/common/architecture.md` "모듈 경계", `docs/dev/risk.md`.
- 그 밖은 필요할 때 읽는다. plan에 없는 큰 탐색이 필요하면 plan이 모자란 것이니 멈춘다.

## 2. 스택 시작

- docs 브랜치를 스택의 맨 아래로 삼는다: `gh stack init work/$ARGUMENTS/docs`(이미 있는 브랜치를 그대로 쓴다).
- 이미 스택이 있으면(멈췄다가 다시 부른 경우) `gh stack view`로 어디까지 했는지 보고, 다음 단위부터 이어 간다.

## 3. 단위마다 (Units 위에서부터)

1. **층 만들기**: `gh stack add work/$ARGUMENTS/<단위 이름>`. 단위 이름은 단위 제목을 짧은 영어 kebab-case로(`review-notification`).
2. **테스트 먼저**: plan의 Tests를 테스트로 쓴다. 인수 테스트는 HTTP 입구로(`acceptance/<기능>/`, `@DisplayName`은 `"<ID> <상황> → <기대>"`). 기대값은 intent·spec에서 가져온다. 돌려서 **실패하는 것을 보고**, 그 출력을 남긴다. 구현 없이 통과하면 테스트를 고친다.
3. **테스트 커밋**: `test(<모듈>): <무엇> (<ID>)`.
4. **구현**: 테스트를 통과할 만큼만. plan의 Shape와 Touches를 따른다. 고친 폴더의 `CLAUDE.md`를 따른다.
5. **확인**: plan의 Verify(단위별 명령, 그다음 전체 `./gradlew test`). 모듈 경계 검사(`ModularityTest`, `ArchitectureRulesTest`)도 여기서 같이 돈다. 출력을 남긴다.
6. **리뷰 두 갈래**: 아래 "리뷰"대로 새 서브에이전트 둘을 동시에 돌린다. 이 층의 diff만 넘기고, 이 대화의 맥락은 넘기지 않는다.
7. **고치기**: 리뷰의 "높음"은 고치고 5부터 다시 한다. "중간"은 고치거나, 고치지 않는 이유를 PR 본문에 남긴다. "낮음"은 남기기만 한다.
8. **plan과 달라졌으면**: plan.md의 Changes에 한 줄 더한다(`<단위>: 무엇을 왜 바꿨나`). 이 층의 커밋에 넣는다.
9. **구현 커밋**: `feat(<모듈>): <무엇> (<ID>)`.
10. 다음 단위로.

## 리뷰

서브에이전트 둘. 서로의 결과를 보지 않는다. 둘 다 "스타일(이름 취향, 포맷, 주석 문장)은 빼라"고 시킨다. 찾으라고 하면 늘 무언가 찾아내므로, 확실한 것만 `높음·중간·낮음`과 `파일:줄`로 받는다.

- **① spec 대조** (넘길 것: 이 층의 diff, intent의 이 단위 Done when, spec, plan의 이 단위)
  > 이 diff가 이 단위의 완료 기준을 다 채웠나? 빠진 것, 시키지 않았는데 한 것, 했지만 잘못 만든 것만 적어라. 테스트가 완료 기준을 실제로 확인하나(코드를 틀리게 바꾸면 실패하나, 기대값이 명세에서 왔나)도 봐라. 스타일은 빼라.
- **② 위험·규칙** (넘길 것: 이 층의 diff, `docs/dev/risk.md`, 고친 폴더의 `CLAUDE.md`, `docs/common/architecture.md` "모듈 경계")
  > risk.md의 의심 신호에 걸린 줄마다 "물어볼 질문"에 답해라(그 답을 확인하는 테스트 이름과 함께, 없으면 없다고). CLAUDE.md 규칙과 모듈 경계를 어긴 곳을 적어라. 스타일은 빼라.

②의 질문·답은 그대로 PR 본문 Review focus의 재료가 된다. ①에서 나온 "일부러 안 한 것"은 Scope의 재료가 된다.

## 4. 올리기

- 모든 단위가 끝나면 `gh stack submit --auto --open`으로 스택 전체를 올린다.
- 층마다 PR 제목과 본문을 고친다(`gh pr edit`). 제목은 커밋 형식(`feat(<모듈>): <무엇> (<ID>)`), 명령형 한 문장. 본문은 `.github/pull_request_template.md`를 채우고, 안내 주석은 지운다. 40줄 안쪽.
  - **Stack 줄**: 몇 번째 층인지, plan의 Units 번호, Done when의 ID
  - **Why**: 이 단위가 무엇을 동작하게 하나, 이 방법을 고른 이유와 약점(plan의 Shape·Rejected에서)
  - **What changed**: 1~3불릿이나 가장 작은 그림 하나. 파일별 목록은 쓰지 않는다
  - **Evidence**: 테스트가 구현 전에 실패한 출력 → 통과한 출력, Verify 출력
  - **Review focus**: Reversible(마이그레이션·API 계약·삭제가 있으면 no와 이유), 리뷰 ②의 위험 줄마다 `파일:줄` — 질문 — 답 — 테스트, Changed expectations(없어야 정상), 고치지 않은 리뷰 지적과 이유
  - **Scope**: Not in this PR(다음 층, Deferred), Out of scope changes(Touches 밖을 고쳤으면 이유)
- 맨 아래 docs 층 PR 본문은 "intent·spec·plan. `/design`과 `/slice`에서 승인됨"과 plan의 Units 목록.

## 5. 끝

보여 줄 것:

- **머지할 순서**: 아래 층부터 PR 번호, 한 줄 설명, Risk. 사람이 코드까지 볼 층(Risk가 있는 층)과 증거만 봐도 되는 층을 나눠서
- 남은 리뷰 지적, plan의 Changes, Deferred
- 머지는 사람이 한다: `gh stack merge <맨 위 PR> --yes --squash`(그 아래 층까지 아래부터). 머지하면 `docs/dev/roadmap.md`의 그 줄 상태 칸에 PR 번호를 적는다.

## 멈출 때 (사람을 부르는 경우는 이것뿐)

1. spec·plan에 답이 없거나 서로 어긋난다.
2. 같은 테스트를 세 번 고쳐도 통과하지 못한다.
3. plan의 Touches 밖 모듈을 고쳐야 한다.
4. 되돌리기 어려운 일: 기존 테이블·칼럼을 바꾸거나 지우는 마이그레이션, 이미 나간 API 계약 변경, 데이터 삭제.
5. 새 인프라나 코드 모양을 바꾸는 라이브러리가 필요하다(루트 `CLAUDE.md` "멈추고 물어볼 때").
6. 리뷰 "높음"을 고칠 수 없다.

멈출 때는 지금까지 쌓은 층, 멈춘 곳과 이유, 필요한 결정(선택지와 추천), 답을 받으면 어디서부터 다시 하는지를 보여 준다. 다시 `/build $ARGUMENTS`를 부르면 2의 "이어 가기"로 시작한다.

## 하지 않는 것

- 테스트를 통과시키려고 테스트의 기대값을 바꾸거나, 테스트를 지우거나 끄지 않는다. 기대값이 틀렸다고 보이면 멈춘다(1번).
- 모듈 경계 검사를 통과하려고 내부 타입을 공개로 옮기기만 하거나, 검사 규칙을 고치지 않는다.
- intent와 spec을 고치지 않는다. plan은 Changes에 더하는 것만 한다.
- PR을 머지하거나 자동 머지를 켜지 않는다. `main`에 직접 푸시하지 않는다.
