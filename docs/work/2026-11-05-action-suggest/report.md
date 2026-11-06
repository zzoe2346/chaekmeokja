# Report: 해보기 제안·저장·목록

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: finish는 상태 행 `FOR UPDATE`, `generating`이면 409, 다시 제안의 저장은 `attempt`·`generating` 조건 (spec Decisions, 위험: 동시성)
- design: LLM 응답의 근거는 번호(`S1`…)로 받고 서버가 문구 길이·근거 범위를 검사, 어긋난 제안은 버림 (spec Decisions, 위험: 외부호출)
- design: 외 5개는 spec Decisions
- slice: 단위가 여덟 개다. 제안·다시 제안·저장(1~4)과 목록·삭제·요약·서재(5~8)를 두 폴더로 나눴어야 했다
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 표 셋과 인덱스를 단위 1의 `V10__action.sql` 하나에 모두 둔다 (spec "데이터"가 마이그레이션 하나로 적었다)
- slice: 단위 1의 선점은 `none`일 때만 가져가고, 오래된 `generating` 가져가기·저장의 `attempt` 조건·호출 상한은 단위 2에서 더한다. 그 사이 죽은 요청의 `generating`은 남는다 (같은 스택 안이다) (위험: 동시성)
- slice: 책 상세 `actionCount`(LIB-04)는 목록 단위(5)에 둔다 (V40·V52가 목록과 같은 쿼리를 본다)
- slice: V35·V47·V55는 지우기 단위(6), V54·V56은 요약 단위(7)에 둔다 (그 API가 모두 생기는 단위에 둬야 구현 전에 실패한다)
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
