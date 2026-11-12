# Report: 실제 사진에서 형광펜·밑줄 문장을 놓치지 않는 표시 판정 (WRK-10)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: 종이 밝기 닫기가 사진마다 한 번 더 돈다. 측정상 한 장에 수십 ms (spec Decisions, 위험: 자원소모, 묻지 않음)
- design: 실제 시험 사진 13장(약 6.4MB)을 Git LFS 없이 커밋하고 루트 CLAUDE.md 사진 규칙에 예외를 둔다 (spec Decisions)
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 단위 하나로 둔다. 회귀 자료·문서를 나누면 뒤 단위 Verify가 구현 전에도 통과한다 (plan Rejected)
- slice: 시험 사진·기기 OCR은 앞 세션 scratchpad의 `ocrdbg/p<n>.jpg`·`p<n>.dev.json`을 쓴다. 설계 세션의 비교 스크립트가 읽은 파일과 같다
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
