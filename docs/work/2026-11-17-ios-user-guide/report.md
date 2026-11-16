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
- guide-sheet: 점의 읽는 이름은 `"4장 중 \(page + 1)번째"`로 카드 수를 글자로 둔다 (V10이 이 글자를 본다. 카드 수가 바뀌면 함께 고친다)
- guide-sheet: `LoopingIllustration`은 제네릭이 아닌 internal 타입으로, 그림은 `AnyView`로 받는다 (테스트가 `LoopingIllustration.progress`를 타입 인자 없이 부른다)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 그림 판에 `clipShape`가 없어 좁은 화면·큰 글자에서 그림이 판 밖으로 나갈 수 있음 (GuideSheet `GuidePageView`) | Low | kept | 가장 좁은 그림(330pt)보다 좁은 기기가 없다. 사람이 폰에서 본다(spec Deferred) | guide-sheet |
| 점 읽는 이름 "4장"이 `GuidePage.all.count`와 따로 있음 | Low | kept | V10이 글자를 본다. 카드 수는 spec 표로 고정 | guide-sheet |
| `LoopingIllustration.progress`가 period 0이면 NaN, 음수 elapsed면 음수 | Low | kept | 부르는 곳은 고정 주기(2.6~4.8)와 양수 시각뿐 | guide-sheet |
| V5가 `guideOpensFirstTime`이 false인 상태에서만 `openGuide()`를 봄 | Low | kept | `GuideStore`가 단위 2. 단위 2 V4 대조군이 메운다 | guide-sheet |

## Not tested
- guide-sheet: 그림 네 개가 시안대로 움직이는지, 라이트·다크·대비 증가·가장 큰 글자 (App-only)
- guide-sheet: `TabView` 넘김과 점의 연동, "다음" 버튼이 `GuideSheet.next`를 부르는지 (V11은 함수만 본다)
- guide-sheet: 시트를 밀어 닫을 때 `guideDidDismiss()`가 불리는지 (`.sheet(onDismiss:)` 연결은 소스 검사에도 없음)
- guide-sheet: ? 버튼이 실제로 튀는지 (`symbolEffect`는 글자 검사뿐)
- guide-sheet: V6의 닫기 이름 검사는 `Button(role: .close)`에서 3줄 안만 본다
