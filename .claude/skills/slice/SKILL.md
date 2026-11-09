---
name: slice
description: /design으로 만든 작업 폴더의 intent·spec을 읽고, 스택 PR 단위로 나눈 plan.md를 쓴다. 사람에게 묻지 않는다. spec으로 정할 수 없는 것은 가정하고 report.md에 적은 뒤 커밋하고 /build로 이어 간다. 코드는 고치지 않는다.
argument-hint: "<작업 폴더 이름, 예: 2026-11-05-user-settings>"
disable-model-invocation: true
---

# /slice $ARGUMENTS

`docs/work/$ARGUMENTS/`의 intent와 spec을 구현 단위로 나눈다. 단위 하나는 스택 PR 하나다. 사람은 `/design`에서 intent와 위험 결정만 정했고, 나머지 spec과 Verify는 `/design`이 정하고 `verify-reviewer`가 봤다. 단위 나누기는 되돌릴 수 있는 일이라 묻지 않는다. spec으로 정할 수 없는 것은 가정하고 `report.md`에 적는다. 코드는 고치지 않는다.

## 1. 확인부터

- 브랜치 `work/$ARGUMENTS/docs`로 옮기고 `git rebase origin/main`으로 최신 main 위에 올린다(낡은 코드를 보고 plan을 쓰지 않게). 브랜치가 없거나 그 브랜치에 `intent.md`·`spec.md`가 없으면 무엇이 없는지 말하고 멈춘다(`/design`이 먼저다).
- 이미 `plan.md`가 있으면 다시 쓰지 않고 5의 끝(`/build`로 이어 가기)으로 간다.
- spec의 `depends:` 폴더가 모두 `main`에 머지됐는지 본다(`python3 -I scripts/queue_status.py`). 아니면 무엇을 기다리는지 말하고 멈춘다. `depends:` 줄이 없는 spec은 none으로 본다.
- intent·spec을 읽은 뒤, 더 읽을 것을 한 줄 근거와 함께 적고 읽는다(묻지 않는다). 보통은 spec의 "previous" 폴더, spec이 가리키는 공통 문서, `docs/dev/risk.md`, 바꿀 모듈의 코드다. spec에 `screens:` 줄이 있으면 그 보드를 Artifact 도구로 캔버스에서 읽는다(적힌 버전과 지금 버전이 다르면 report.md Read first에 적는다).

## 2. 지금 코드를 본다

바꿀 모듈의 코드를 읽는다(읽기만). 이미 있는 것, 진행 중인 PR(`gh pr list`), 이 일이 기대는 것을 Current state에 적을 만큼만 찾는다.

## 3. 초안을 쓴다

아래 틀대로 쓴다. 지킬 것:

- **단위는 사용자 관점으로 자른다.** 단위 하나가 API부터 테스트까지 기능 하나를 끝까지 꿰뚫고, 혼자 테스트할 수 있어야 한다. 테이블만, API만 하는 단위로 자르지 않는다. 정리(prefactor)가 필요하면 맨 앞 단위로 둔다.
- **intent의 완료 기준 ID는 모두** 어느 단위의 Done when이나 App-only에 들어간다.
- **Tests는 spec Verify의 ID로** 쓴다(`V1, V4, V7`). spec의 Verify ID는 모두 어느 한 단위에 들어간다. 단위를 나누다 Verify에 없는 시나리오가 필요해 보이면 Tests에 지어 넣지 않고 report.md Risk decisions에 `kept`로 적는다. spec에 Verify ID가 없는 옛 형식이면 지금처럼 어느 입구에서 무엇을 확인하나를 쓴다.
- **Verify는 그 응답이 처음 나오는 단위에 둔다.** "그 동작을 다듬는 단위"가 아니다. 앞 단위의 뼈대가 같은 응답(404·409·200, 기본 본문)을 이미 내면, 뒤 단위에 둔 테스트는 구현 전에도 통과해 아무것도 확인하지 않는다. 단위마다 "이 단위가 끝나면 어떤 요청에 어떤 응답이 처음 나오나"를 적어 보고 맞춘다. 모듈 방향 Verify(ADR 0008)는 그 의존이 처음 생기는 단위에 둔다.
  - iOS·워커는 응답 대신 "이 단위가 끝나면 처음 생기는 것"(화면 상태, 화면 모델·타입·메서드 이름, 지워지는 파일, 큐에 남는 행)을 단위마다 적는다. 앞 단위 구현만으로 같은 판정이 나는 Verify(이미 있는 정리 코드가 지움, 이미 있는 한도가 막음)는 그 앞 단위로 옮긴다. 옮길 수 없으면 그 단위가 처음 만드는 이름을 거쳐 확인하게 Interface에 적는다.
- **spec Decisions에 `고칠 머지된 테스트:` 줄이 있으면** Current state에 `먼저 머지: 고칠 머지된 테스트 <파일> (폴더 없는 PR, /build가 연다)`로 적는다.
- **Touches는 모듈과 계층까지만.** 파일 이름은 쓰지 않는다. 모듈 경계를 넘으면 적는다.
- **Risk는 `docs/dev/risk.md` 표의 이름**으로. 없으면 none.
- **Size가 L이면 쪼갠다.** 단위가 대여섯 개를 넘거나 서로 기다릴 필요 없는 묶음이 보이면, 그대로 진행하되 "폴더를 둘로 나눴어야 했다"를 report.md Read first에 적는다.
- spec에 답이 없어 단위를 정할 수 없으면 spec에 가장 가까운 해석으로 정하고 report.md Assumptions에 적는다. 정할 수 없을 만큼 크면 Deferred로 뺀다.

## 4. 스스로 점검하고 적는다

초안을 아래로 점검한다. 묻지 않는다.

- intent의 완료 기준 ID와 spec의 Verify ID가 모두 어느 단위(또는 App-only)에 들어갔다. 빠졌으면 넣는다.
- spec Decisions에서 `(위험: …, 묻지 않음)`, `(코드 모양)`, `(바꾸기)`가 붙은 줄은 report.md Read first에 `- design: <무엇> (spec Decisions)`로 옮긴다. 사람이 spec을 보지 않았으니 여기서 처음 본다. 세 줄까지, 넘으면 큰 것부터 두 줄과 `- design: 외 <n>개는 spec Decisions`.
- spec에 답이 없어 정한 것은 report.md Assumptions에 `- slice: <무엇을 어떻게> (이유)`로 적는다. 위험(risk.md)에 걸린 결정이면 줄 끝에 `(위험: <이름>)`을 붙인다. 리뷰 ②가 다시 보고 `/build`가 Risk decisions에 판단을 적는다.

쪼갠 크기, 순서, Depends on은 네가 정한다.

## 5. 남기기

- `docs/work/$ARGUMENTS/plan.md`와 `docs/work/templates/report.md`로 만든 `report.md`(4에서 적은 줄과 함께)를 저장하고 같은 브랜치에 커밋한다. 커밋 메시지: `docs(<도메인>): <무엇> plan`. 푸시와 PR은 하지 않는다.
- 단위 목록(번호, 제목, Risk), Deferred, report.md에 적은 줄을 짧게 보여 준다.
- 이어서 `.claude/skills/build/SKILL.md`를 읽고 `$ARGUMENTS` 자리에 이 폴더 이름을 넣어 그대로 한다. 사람의 말을 기다리지 않는다.

## plan.md 틀

```markdown
# Plan: <한 줄 제목>

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
<!-- 이 일과 관련해 이미 있는 코드와 진행 중인 PR. 2~3줄. 먼저 머지돼야 하는 PR이 있으면 "먼저 머지: #<번호>", 아직 PR이 없는 고칠 머지된 테스트면 "먼저 머지: 고칠 머지된 테스트 <파일>" (/build 시작 조건) -->

## Shape
<!-- 새 테이블·칼럼, 주요 타입과 메서드 이름, 다른 모듈에 공개할 것. 몇 줄 -->

## Verify
<!-- 통과/실패로 답하는 명령. 전체와 단위별 -->

## Units
<!-- 위에서부터. 단위 하나 = 스택 PR 하나 -->

### 1. <사용자 관점으로 무엇이 동작하나>
- Branch: <영어 kebab-case 층 이름, 예: review-notification. /build가 work/<폴더>/<Branch>로 만든다>
- Depends on: <단위 번호, 없으면 none>
- Done when: <intent의 ID>
- Tests: <spec Verify의 ID, 예: V1, V4>
- Touches: <모듈과 계층>
- Risk: <risk.md의 이름, 없으면 none>
- Size: <S·M·L>

## App-only
<!-- 자동 테스트(서버 인수 테스트, iOS 테스트 계획)로 확인할 수 없는 완료 기준. 없으면 none -->

## Rejected
<!-- 버린 선택지와 이유 -->

## Deferred
<!-- 이번에 안 하는 것, 아직 못 정한 것. 없으면 none -->
```

## report.md

틀은 [`docs/work/templates/report.md`](../../../docs/work/templates/report.md). 작업 폴더에 복사하고 맨 위 안내 주석은 지운다.

## 하지 않는 것

- 코드를 고치지 않는다. intent와 spec도 고치지 않는다. 바꿔야 할 것 같으면 report.md Read first에 적는다.
- spec에 없는 것을 정했으면 빠짐없이 report.md에 적는다.
- 진행 체크박스를 두지 않는다. 진행은 스택 PR이 보여 준다.
