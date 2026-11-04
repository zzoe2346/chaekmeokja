---
name: slice
description: /design으로 만든 작업 폴더의 intent·spec을 읽고, 스택 PR 단위로 나눈 plan.md를 쓴다. 쪼갠 크기·순서·빠진 것을 질문으로 확인받고, 승인되면 같은 브랜치에 커밋한다. 코드는 고치지 않는다.
argument-hint: "<작업 폴더 이름, 예: 2026-11-05-user-settings>"
disable-model-invocation: true
---

# /slice $ARGUMENTS

`docs/work/$ARGUMENTS/`의 intent와 spec을 구현 단위로 나눈다. 단위 하나는 스택 PR 하나다. 정하는 것은 사람이고, 너는 초안을 쓰고 묻는다. 코드는 고치지 않는다.

## 1. 확인부터

- 폴더에 `intent.md`와 `spec.md`가 있는지, 브랜치 `work/$ARGUMENTS/docs`가 있는지 본다. 없으면 무엇이 없는지 말하고 멈춘다(`/design`이 먼저다).
- 그 브랜치로 옮긴다.
- intent·spec을 읽은 뒤, 더 읽을 것을 근거와 함께 내놓고 확인받는다(`/design` 1과 같은 방식). 보통은 spec의 "이전:" 폴더, spec이 가리키는 공통 문서, `docs/dev/risk.md`, 바꿀 모듈의 코드다.

## 2. 지금 코드를 본다

확인받은 범위에서 바꿀 모듈의 코드를 읽는다(읽기만). 이미 있는 것, 진행 중인 PR(`gh pr list`), 이 일이 기대는 것을 Current state에 적을 만큼만 찾는다.

## 3. 초안을 쓴다

아래 틀대로 쓴다. 지킬 것:

- **단위는 사용자 관점으로 자른다.** 단위 하나가 API부터 테스트까지 기능 하나를 끝까지 꿰뚫고, 혼자 테스트할 수 있어야 한다. 테이블만, API만 하는 단위로 자르지 않는다. 정리(prefactor)가 필요하면 맨 앞 단위로 둔다.
- **intent의 완료 기준 ID는 모두** 어느 단위의 Done when이나 App-only에 들어간다.
- **Tests는 spec Verify의 ID로** 쓴다(`V1, V4, V7`). spec의 Verify ID는 모두 어느 한 단위에 들어간다. 단위를 나누다 Verify에 없는 시나리오가 필요해 보이면 지어내지 않고 묻는다. spec에 Verify ID가 없는 옛 형식이면 지금처럼 어느 입구에서 무엇을 확인하나를 쓴다.
- **Touches는 모듈과 계층까지만.** 파일 이름은 쓰지 않는다. 모듈 경계를 넘으면 적는다.
- **Risk는 `docs/dev/risk.md` 표의 이름**으로. 없으면 none.
- **Size가 L이면 쪼갠다.** 단위가 대여섯 개를 넘거나 서로 기다릴 필요 없는 덩어리가 보이면, 이 폴더를 나누자고 제안한다(`/design`을 둘로).
- spec에 답이 없어 단위를 정할 수 없으면 지어내지 않는다. 묻거나 Deferred에 적는다.

## 4. 질문으로 확인받는다

초안을 보여 준 뒤, 아래를 `/design`과 같은 모양(❓ 질문, ➡️ 추천)으로 한 번에 묻는다. "응"이면 추천을 받아들인다.

1. **쪼갠 크기와 순서**: 단위 하나가 PR 하나로 볼 만한가, Depends on이 맞나, 합치거나 더 쪼갤 것이 있나
2. **빠진 것**: intent의 완료 기준 ID와 spec의 Verify ID가 모두 들어갔나(빠진 ID가 있으면 이름을 댄다)
3. **Risk와 Deferred**: 위험에 걸린 결정이 spec에서 이미 정해졌나, 미룬 것을 이번에 안 해도 되나

답에 따라 고치고, 질문이 남지 않을 때까지 간다.

## 5. 남기기

- 승인되면 `docs/work/$ARGUMENTS/plan.md`로 저장하고 같은 브랜치에 커밋한다. 커밋 메시지: `docs(<도메인>): <무엇> plan`. 푸시와 PR은 하지 않는다.
- 끝으로 보여 준다: 단위 목록(번호, 제목, Risk), Deferred, 다음에 할 말 "`/build <폴더 이름>`"(`docs/work/` 없이, 예: `/build 2026-11-04-user-settings`).

## plan.md 틀

```markdown
# Plan: <한 줄 제목>

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
<!-- 이 일과 관련해 이미 있는 코드와 진행 중인 PR. 2~3줄 -->

## Shape
<!-- 새 테이블·칼럼, 주요 타입과 메서드 이름, 다른 모듈에 공개할 것. 몇 줄 -->

## Verify
<!-- 통과/실패로 답하는 명령. 전체와 단위별 -->

## Units
<!-- 위에서부터. 단위 하나 = 스택 PR 하나 -->

### 1. <사용자 관점으로 무엇이 동작하나>
- Depends on: <단위 번호, 없으면 none>
- Done when: <intent의 ID>
- Tests: <spec Verify의 ID, 예: V1, V4>
- Touches: <모듈과 계층>
- Risk: <risk.md의 이름, 없으면 none>
- Size: <S·M·L>

## App-only
<!-- 서버 테스트로 확인할 수 없는 완료 기준. 없으면 none -->

## Rejected
<!-- 버린 선택지와 이유 -->

## Deferred
<!-- 이번에 안 하는 것, 아직 못 정한 것. 없으면 none -->

## Changes
<!-- 구현하다 위 계획과 달라졌을 때만, 그 단위의 층에서 한 줄씩 더한다. 처음에는 비어 있다 -->
```

## 하지 않는 것

- 코드를 고치지 않는다. intent와 spec도 고치지 않는다. 바꿔야 하면 멈추고 말한다.
- 사람 대신 단위를 확정하지 않는다.
- 진행 체크박스를 두지 않는다. 진행은 스택 PR이 보여 준다.
