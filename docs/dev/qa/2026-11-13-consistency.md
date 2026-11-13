# QA11: iOS 일관성 점검, 코드 읽기 (2026-11-13)

- Build: `main` `440f672` 무렵, 앱을 돌리지 않고 화면 코드를 읽음(Linux 세션). 테스트는 `ios-ci`(맥 러너의 `xcodebuild test`)로 확인
- Scope: 같은 UI를 화면마다 따로 그린 곳, 간격·모서리 숫자를 직접 쓴 곳
- Not covered: 시뮬레이터로 화면을 보지 않음. 점검 항목별 원래 번호 목록은 PR #338 대화에만 있고, 여기에는 묶음으로 적음
- Linear: SEO-63

## Findings

| ID | Screen | Severity | Status | PR |
| --- | --- | --- | --- | --- |
| QA11-01 | S10 해보기 제안, S08 되짚어 보기 | P3 | fixed | #340 |
| QA11-02 | 체크 다섯 곳 | P3 | fixed | #338 |
| QA11-03 | 안내 띠 세 곳 | P3 | fixed | #338 |
| QA11-04 | S10 문구 고치기 시트 | P3 | fixed | #338 |
| QA11-05 | 아래 버튼 묶음 (S16 복습 카드, S04 책 추가) | P3 | fixed | #338 |
| QA11-06 | 화면 코드의 간격·모서리 숫자 | P3 | fixed | #338 |
| QA11-07 | S03 "오늘의 복습 문장" 카드 | P3 | kept | 사용자 결정(2026-11-13) |

## QA11-01 화면이 DS 카드와 같은 카드를 따로 그림

- AS-IS: 해보기 제안의 `ActionSuggestCardView`와 되짚어 보기 사진 카드가 `ActionCard`, `PhotoCell`과 같은 모양을 화면 코드로 다시 그렸다.
- TO-BE: 두 화면이 DS 컴포넌트를 쓴다. `ActionCard`에 머리말 빼기, 출처 문장 여러 개, 연필 버튼을 더했고, `PhotoCell`은 썸네일 자리를 쓰는 쪽이 채운다(64×84pt).
- Fix: `Components/ActionCard.swift`, `Components/PhotoCell.swift`, `ActionSuggestView.swift`, `ReviewView.swift`
- 뺀 것: 한 곳에서만 쓰는 오늘의 복습 문장 카드와 되짚어 보기 문장 행은 DS에 옵션만 늘어나 화면 코드로 둔다.

## QA11-02~06 체크, 안내 띠, 고치기 시트, 버튼, 숫자

- AS-IS: 체크 원 색, 안내 띠 모양, 고치기 시트 틀, 아래 버튼 폭이 화면마다 조금씩 달랐다. 간격·모서리에 2, 6, 10, 14, 18, 20 같은 숫자를 직접 썼다.
- TO-BE: 체크는 `DSCheckMark`(안 고른 것 `control-off`), 안내 띠는 `DSToast`. 문구 고치기 시트는 다른 고치기 시트와 같은 틀(오른쪽 "저장"). 아래 버튼은 `safeAreaBar` + 가로 채움. 숫자는 `DSSpacing`(새 `s5` 20pt), `DSRadius`, `DSSize.primaryButtonHeight`(50pt).
- Fix: PR #338. 규칙은 [`design-system.md`](../../design/design-system.md) "간격과 모양", "버튼"
- Verify: `RadiusColorRowSourceTests` IOS-26 V13(숫자 cornerRadius 허용 0곳), `DesignTokenTests`

## QA11-07 오늘의 복습 문장 카드는 지금 모양 유지

- 다른 문장 카드와 달리 `brand-tint` 면에 `brand` 머리말·출처와 `chevron.right`를 쓴다.
- 누르면 복습 카드로 가는 자리라 그대로 두기로 했다. 예외로 [`design-system.md`](../../design/design-system.md) 문장 카드 절에 적었다.
