# Report: 서재 ? 버튼과 사용자 가이드 시트

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 로그·이벤트에 남기는 것 없음 (위험: 데이터노출, 묻지 않음) (spec Decisions)
- guide-first-time: 가이드를 미루는 조건에 서재의 책 고르기·책 추가 시트를 더했다. spec은 복습 카드와 세션 화면만 적었다 (리뷰 ②)

## Assumptions

- slice: 넘김 함수는 `GuideSheet.next(page:close:) -> Int`, 마지막 장에서 `close()`를 부르고 같은 장을 돌려준다 (spec V11 "닫힘 1번"을 셀 수 있게)
- slice: `guideHintCount`와 `guideDidDismiss()`를 단위 1에서 만든다. 단위 1에서는 늘 0이다 (V5·V6이 이 이름을 본다)
- slice: screens.md 문서 줄(V14)은 단위 1에 둔다 (S02·S03 줄이 ? 버튼과 시트를 말하므로)
- guide-sheet: 점의 읽는 이름은 `"4장 중 \(page + 1)번째"`로 카드 수를 글자로 둔다 (V10이 이 글자를 본다. 카드 수가 바뀌면 함께 고친다)
- guide-sheet: `LoopingIllustration`은 제네릭이 아닌 internal 타입으로, 그림은 `AnyView`로 받는다 (테스트가 `LoopingIllustration.progress`를 타입 인자 없이 부른다)

## Changes
- guide-first-time: 서재의 책 고르기·책 추가 시트가 떠 있어도 가이드를 미룬다. spec은 복습 카드와 세션 화면만 적었다 (리뷰 ②, 겹치면 표시만 켜지고 가이드가 영영 저절로 뜨지 않는다)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 그림 판에 `clipShape`가 없어 좁은 화면·큰 글자에서 그림이 판 밖으로 나갈 수 있음 (GuideSheet `GuidePageView`) | Low | kept | 가장 좁은 그림(330pt)보다 좁은 기기가 없다. 사람이 폰에서 본다(spec Deferred) | guide-sheet |
| 점 읽는 이름 "4장"이 `GuidePage.all.count`와 따로 있음 | Low | kept | V10이 글자를 본다. 카드 수는 spec 표로 고정 | guide-sheet |
| `LoopingIllustration.progress`가 period 0이면 NaN, 음수 elapsed면 음수 | Low | kept | 부르는 곳은 고정 주기(2.6~4.8)와 양수 시각뿐 | guide-sheet |
| V5가 `guideOpensFirstTime`이 false인 상태에서만 `openGuide()`를 봄 | Low | kept | `GuideStore`가 단위 2. 단위 2 V4 대조군이 메운다 | guide-sheet |
| 서재의 책 고르기·책 추가 시트가 떠 있을 때 가이드를 띄우면 표시만 켜지고 시트는 안 뜸 (`presentGuideIfFirstTime`) | Medium | fixed | 그 두 시트가 떠 있으면 미룬다. 테스트는 없다(Verify 밖) | guide-first-time |
| `GuideStore` 기본값 `.standard`가 테스트 호스트에 표시를 남겨, 다른 서재 테스트의 `isGuidePresented`가 실행마다 달라질 수 있음 | Medium | kept | spec Decisions대로(SES-02와 같음). `isGuidePresented`를 보는 테스트는 따로 만든 `UserDefaults`만 쓴다. 다른 테스트 결과는 같다 | guide-first-time |
| 덮개가 걷힐 때마다 `presentGuideIfFirstTime()`을 불러, 서재 탭이 아닐 때 다른 탭 위로 시트가 뜰 수 있는지 모름 | Medium | kept | 이미 본 기기면 막힌다. 처음이면서 서재가 만들어진 뒤 다른 탭에서 덮개가 걷히는 길만 남아 좁다. 사람이 폰에서 본다 | guide-first-time |
| V13이 덮개 걷힘 연결을 소스 글자 수로만 봄 | Low | kept | spec V13이 소스 검사로 정했다 | guide-first-time |

## Not tested
- guide-sheet: 그림 네 개가 시안대로 움직이는지, 라이트·다크·대비 증가·가장 큰 글자 (App-only)
- guide-sheet: `TabView` 넘김과 점의 연동, "다음" 버튼이 `GuideSheet.next`를 부르는지 (V11은 함수만 본다)
- guide-sheet: 시트를 밀어 닫을 때 `guideDidDismiss()`가 불리는지 (`.sheet(onDismiss:)` 연결은 소스 검사에도 없음)
- guide-sheet: ? 버튼이 실제로 튀는지 (`symbolEffect`는 글자 검사뿐)
- guide-sheet: V6의 닫기 이름 검사는 `Button(role: .close)`에서 3줄 안만 본다
- guide-first-time: 실제 화면에서 덮개가 걷힐 때 `onChange`가 불려 시트가 뜨는지 (V13은 글자 수, 모델 호출만)
- guide-first-time: 알림으로 복습 카드를 연 채 처음 켠 흐름 전체
- guide-first-time: 책 고르기·책 추가 시트가 떠 있을 때 미루는 것 (리뷰 ②로 더한 가드, 테스트 없음)
