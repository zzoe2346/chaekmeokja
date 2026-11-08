# Report: iOS 기반 결정과 빈 앱 뼈대

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: build 시작 조건: #149(채점 파일 두 개) 머지 필요
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- slice: 채점 파일 두 개(`ios/.swift-format`, `ios/Chaekmeokja.xctestplan`)를 spec은 이 폴더가 만든다고 봤지만 #148이 채점 파일로 정해 스택이 만들 수 없다. 폴더 없는 PR #149로 먼저 둔다(사람 머지)
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 앱·앱 테스트 타깃 ID를 `CA…01`, `CA…02`로 고정한다 (#149 테스트 계획이 가리키는 값)
- slice: `Features/` 빈 폴더는 만들지 않는다 (git이 빈 폴더를 담지 않음, SEO-27이 만든다)
- slice: `.swift-format`은 기본값에서 들여쓰기 4칸, 줄 길이 120만 바꿨다 (Xcode 기본 들여쓰기와 맞춤)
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
