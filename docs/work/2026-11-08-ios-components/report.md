# Report: iOS 디자인 시스템 컴포넌트 7종

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- slice: 이번 스택은 사람이 시뮬레이터 컴포넌트 보기에서 모양을 본 뒤 머지한다(지휘 세션 요청). `/ship` 머지를 하지 않고 멈춘다.

## Assumptions
- slice: 누르는 동작(V12, V23, V24, V25)은 뷰 탐색 라이브러리 없이 컴포넌트의 `Parts` 순수 값에 담긴 동작 클로저를 불러 확인한다 (spec `Dependencies: none`, 접근성 문구를 순수 함수로 두는 spec 방식을 넓힘)
- slice: 캔버스 v2-CaptureBlur의 흐린 사진 안내는 카메라 위 어두운 유리 카드지만, WarningCard는 `design-system.md`대로 `warning-tint` 면으로 만든다 (보드와 다르면 design-system.md를 따름)
- slice: WarningCard 문구는 보드에서 가져온다. 흐림 "흐리게 찍혔어요" / "다시 찍을까요?", 인식 실패 "글자를 잘 읽지 못했어요" / "사진이 흐려서 표시한 문장을 찾지 못했어요. 어떻게 할까요?" (spec에 문구 없음)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
