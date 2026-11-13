# Plan: 디자인 시스템 컴포넌트와 토큰 정리

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- DS 패키지에 `WarningCard`·`ProgressBanner`·`DSPartAction`·`dsSecondary()`가 있고, 화면은 그것을 쓰지 않고 직접 그린다. `StatusChip`은 없다.
- spec 줄 번호는 `55617e5` 기준이고 edit-flow(`4747298`)·copy-tidy(`b02adbf`) 머지로 밀렸다(자리는 같음). `Button(role: .close)`는 지금 7번, `BookAddView`가 더해져 8번(V17).
- 먼저 머지: 없음(spec "고칠 머지된 테스트: 없음").

## Shape
- DS: `DSPartAction.isEnabled`, `WarningCard(disabledSecondaries:)`, `dsSecondary(onSurface:)`·`DSButtonKind.secondaryTint(onSurface:)`, 새 `StatusChip`(`Parts`)와 컴포넌트 보기 칸.
- 앱: `ReviewModel.progress: ReviewProgress?`, `ReviewView.startManualInput()`, `SummaryStatView`. `ConfirmButtonStyle`은 지운다.
- 소스 읽기 테스트는 `TabBarKeptTests`처럼 `ios/Chaekmeokja/Features`의 `.swift`를 읽는다.

## Verify
- 전체: `ios/CLAUDE.md` 테스트 명령(테스트 계획 `Chaekmeokja`)과 포맷 검사
- 단위별: 같은 명령에 `-only-testing:ChaekmeokjaTests/<스위트>`, DS는 `-only-testing:DesignSystemTests/<스위트>`

## Units

### 1. 되짚어 보기의 경고 카드와 소화 중 띠
- Branch: review-cards
- Depends on: none
- Done when: REV-08, REV-01
- Tests: V1, V2, V4, V5
- Touches: DesignSystem 패키지 WarningCard·DSPartAction, iOS 앱 Review 화면과 모델
- Risk: none
- Size: M

### 2. 화면 버튼은 DS 버튼, 떠 있는 버튼 큰 글자 상한
- Branch: ds-buttons
- Depends on: 1
- Done when: CAP-03, IOS-25, IOS-27 (S05·S06 큰 글자 상한)
- Tests: V3, V10, V11, V12, V16
- Touches: DesignSystem 패키지 DSButton, iOS 앱 Capture·Reading·Review·Summary·MySentences 화면
- Risk: none
- Size: M

### 3. 상태 칩과 독서 완료 통계 한 줄
- Branch: chip-and-stats
- Depends on: 2
- Done when: IOS-24, ACT-05
- Tests: V6, V7, V8, V9
- Touches: DesignSystem 패키지 새 StatusChip·Gallery, iOS 앱 BookDetail·Library·Summary 화면
- Risk: none
- Size: S

### 4. 모서리·색·두 줄 행 토큰
- Branch: tokens
- Depends on: 3
- Done when: IOS-26
- Tests: V13, V14, V15
- Touches: iOS 앱 Library·ActionDetail·Agreement·Settings·AccountDelete·HighlightDetail·Review·BookDetail·Actions·BookPicker 화면
- Risk: none
- Size: M

### 5. 닫기 이름과 푸시 화면 작은 제목
- Branch: close-and-titles
- Depends on: 4
- Done when: IOS-27 (닫기), IOS-28
- Tests: V17, V18
- Touches: iOS 앱 ActionSuggest·Review·BookAdd·Actions·MySentences 화면
- Risk: none
- Size: S

### 6. 디자인 시스템 문서
- Branch: ds-docs
- Depends on: 5
- Done when: (문서)
- Tests: V19
- Touches: `docs/design/design-system.md`
- Risk: none
- Size: S

## App-only
- 경고 카드 자리, 칩 색, S11 라벨이 실제로 같은 선인지, 다크·대비 증가·큰 글자 모양: 시뮬레이터 QA(spec Deferred)

## Rejected
- DS 변경만 모은 맨 앞 단위: 혼자 화면에서 바뀌는 것이 없다. 컴포넌트 변경은 처음 쓰는 화면 단위에 둔다.
- 토큰(단위 4)을 맨 앞에: V14 `Color.accentColor` 0번은 책 상세 칩(단위 3)이 빠져야 처음 맞는다.

## Deferred
- spec Deferred 그대로.
