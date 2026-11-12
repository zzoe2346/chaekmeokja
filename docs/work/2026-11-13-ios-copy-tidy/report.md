# Report: 화면 문구 정리

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- slice: spec의 "고칠 머지된 테스트"는 판정 줄이라 준비 줄만 고치는 폴더 없는 PR로는 못 바꾼다. #310처럼 옛 문구와 새 문구를 둘 다 받게 고친 #317을 먼저 머지하고, 정확한 새 문구는 이 스택의 Verify가 본다 (사람이 "머지해"로 승인)
- slice: V3·V9·V12의 "주석 밖 0번" 셈은 단위 1에 둔다. "삭제"·"넘기기"·"찾을 수 없어요"가 모두 단위 1에서 사라진다
- slice: V15(그대로 두는 실패 문구)는 구현 전에도 통과한다. 단위 3에 두고 Not tested에 적는다

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->
- 1: spec 주석 목록에 없던 `DSButton` 주석의 "넘기기"도 "건너뛰기"로 고쳤다(리뷰 ① 지적)

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->
| 1: `DSButton` 주석에 옛 말 "넘기기" | Low | fixed | 같은 층에서 한 줄 고침 | 1 |
| 1: 머지된 404 판정(#317)은 옛·새 문구를 둘 다 받아 되돌림을 못 잡음 | Low | kept | 새 문구 정확 판정은 `SameWordsNotFoundTests`(V12)가 맡는다 | 1 |
| 1: 소스 셈은 한 줄 안 큰따옴표 문자열만 봄 | Low | kept | spec Deferred. 지금 소스에 여러 줄 문자열 문구 없음 | 1 |

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- 1: V1, V2, V9, V11은 소스 글자만 센다. 버튼 동작 연결은 기존 테스트가 맡는다
- 1: V12는 모델 값만 본다. 뷰가 `notFoundMessage`를 그리는지는 보지 않는다
- 1: V10은 `parts(...)`의 제목만 본다
