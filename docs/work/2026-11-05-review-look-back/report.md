# Report: 되짚어 보기 조회·임시 저장·완료

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: 직접 입력은 사진당 10개까지 (spec Decisions, 위험: 자원소모)
- design: 조회의 `pollAfterMs`는 `queued`·`processing`일 때만, `ETag`·`304` (spec Decisions, 위험: 자원소모)
- design: 외 2개는 spec Decisions
- slice: 단위가 일곱 개다. 완료·닫힌 세션·장부(4~6)와 조회·임시 저장(1~3)을 두 폴더로 나눴어야 했다
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 표 넷과 `review_completed_at`을 단위 1의 `V9__review.sql` 하나에 모두 둔다 (spec "데이터"가 마이그레이션 하나로 적었다)
- slice: 완료 단위(4)는 `Idempotency-Key`의 형식만 검사하고, 장부는 단위 6에서 더한다. 그 사이에는 세션 잠금과 "이미 마쳤으면 다시 만들기"가 중복을 막는다 (위험: 중복)
- slice: 권한 Verify(V47~V49)는 그 API가 모두 생기는 단위에 둔다(V48은 3, V47·V49는 4) (마지막 단위에 두면 구현 전에도 통과한다)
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
