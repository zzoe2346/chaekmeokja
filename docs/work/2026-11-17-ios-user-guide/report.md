# Report: 서재 ? 버튼과 사용자 가이드 시트

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 로그·이벤트에 남기는 것 없음 (위험: 데이터노출, 묻지 않음) (spec Decisions)

## Assumptions

- slice: 넘김 함수는 `GuideSheet.next(page:close:) -> Int`, 마지막 장에서 `close()`를 부르고 같은 장을 돌려준다 (spec V11 "닫힘 1번"을 셀 수 있게)
- slice: `guideHintCount`와 `guideDidDismiss()`를 단위 1에서 만든다. 단위 1에서는 늘 0이다 (V5·V6이 이 이름을 본다)
- slice: screens.md 문서 줄(V14)은 단위 1에 둔다 (S02·S03 줄이 ? 버튼과 시트를 말하므로)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
