# Report: 되짚어 보기 문장 묶기를 버튼 하나로

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: build: 먼저 머지할 PR #418
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions

- slice: 먼저 낼 테스트 PR은 자동 묶기에 기대던 준비를 `tapSentence` 뒤 `join`으로 바꾼다. main에서는 이미 묶여 `join`이 아무것도 하지 않고, 새 동작에서는 두 범위를 잇는다. 그래서 그 PR은 main과 스택 둘 다에서 통과한다 (`PhotoSelection.join`의 guard)
- slice: 띠·"따로 두기"·`mergeBanner`·B1 줄을 판정하는 머지된 테스트는 먼저 낼 PR에서 지우고, `Text("나누기")`·"다시 잇기" 1번 이상 판정 줄은 그 줄만 뺀다. 새 판정은 스택의 V3·V6·V9·V10이 본다 (spec Decisions "고칠 머지된 테스트")
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
