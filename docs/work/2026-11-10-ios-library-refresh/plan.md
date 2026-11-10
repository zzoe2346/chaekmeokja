# Plan: 서재와 문장 탭 새 모양, 복습 카드 시트, 탭 바 유지

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `LibraryView`가 칸을 직접 그림(이어서 하기 → 읽고 있는 책 → 오늘의 복습 문장 → 최근에 먹은 문장 → 다 읽은 책). `LibraryModel`에 `sections` 없음. 읽는 책은 세로 줄, 모두 보기 문구 `allReadingBooksText` "읽는 책 N권 모두 보기"(LIB-01 V23이 판정).
- `MySentenceRow`는 `List` 줄. `ReviewCardModel.header` "오늘의 복습", `MainTabView`가 `fullScreenCover(item: reviewCardBinding)`. `toolbar(.hidden, for: .tabBar)` 네 곳(Settings, DeleteReason, BookDetail 두 곳). 열린 PR 없음.
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/ReviewCardTests.swift` (폴더 없는 PR, /build가 연다)

## Shape

- `LibraryModel.sections: [LibrarySection]`, `enum LibrarySection { pending, todayReview, reading, emptyLibrary, recentHighlights, finished }`. 뷰는 이 순서로 그림
- `LibraryModel.todayCard: TodayCard?`(`title` "오늘의 문장", `quotedText`, `source`, `accessibilityLabel`, `accessibilityHint`). 누름은 지금의 `openTodayReview()`
- `LibraryModel.coverBooks: [CoverBook]`(`id`, `title`, `captionText` "문장 N", `paletteIndex`), `showsAllReadingButton: Bool`(보이는 글 "모두 보기"), `allReadingBooksText`는 그대로 둠(VoiceOver 라벨). `LibraryModel.coverLayout(isAccessibilitySize:) -> CoverLayout`(`.carousel`·`.list`)
- DesignSystem: `BookCoverPalette`(`index(for: String) -> Int`, `color(at:)`, `count` 6), `Colors.xcassets`에 `book-cover-1`~`6`(라이트, 다크, 대비 증가), 대비 계산 `ContrastRatio`(테스트가 부르는 공개 함수), `BookCover` 컴포넌트
- `MySentencesModel.Row.footerText`, `MySentenceCard` 뷰가 `MySentenceRow`를 바꿈
- `ReviewCardModel.header` "오늘의 문장", `MainTabView.reviewCardBinding(_ appModel: AppModel) -> Binding<ReviewCardModel?>`(static), `sheet(item:)` + `.large`

## Verify

- 전체: `cd ios && rm -rf build/test.xcresult && timeout 1800 xcodebuild test -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -testPlan Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17' -resultBundlePath build/test.xcresult -derivedDataPath build/DerivedData -skipPackagePluginValidation`
- 포맷: `cd ios && swift format lint --strict --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages`
- 단위별: 위 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>`(패키지는 `DesignSystemTests/<스위트>`)
- 검사: V15, V16의 `git grep` 줄 수

## Units

### 1. 서재 맨 위에 오늘의 문장 카드
- Branch: library-today
- Depends on: none
- Done when: IOS-19
- Tests: V1, V2, V3, V4
- Touches: iOS Library 화면
- Risk: none
- Size: S
- 처음 생기는 것: `LibrarySection`, `sections`, `todayCard`. V3은 `sections.first`가 `.todayReview`인 서재에서 누름을 확인(이름이 없으면 컴파일 실패)

### 2. 읽는 책 색 표지와 가로 넘기기
- Branch: book-covers
- Depends on: 1
- Done when: IOS-20
- Tests: V5, V6, V7, V8
- Touches: DesignSystem 토큰·에셋·컴포넌트, iOS Library 화면
- Risk: none
- Size: M
- 처음 생기는 것: `BookCoverPalette`, `ContrastRatio`, `book-cover-*` 에셋, `coverBooks`, `showsAllReadingButton`, `coverLayout`

### 3. 문장 탭 카드
- Branch: sentence-cards
- Depends on: 2
- Done when: IOS-21
- Tests: V10, V11, V16
- Touches: iOS MySentences 화면
- Risk: none
- Size: S
- 처음 생기는 것: `Row.footerText`, `MySentenceCard`

### 4. 복습 카드 큰 시트
- Branch: review-sheet
- Depends on: 3
- Done when: IOS-22
- Tests: V9, V12, V13, V14
- Touches: iOS ReviewCard 화면, MainTabs
- Risk: 권한
- Size: S
- 처음 생기는 것: 머리 "오늘의 문장", `MainTabView.reviewCardBinding(_:)`, `sheet(item:)`

### 5. 아래 화면에서도 탭 바 남김과 화면 문서
- Branch: tab-bar
- Depends on: 4
- Done when: IOS-23
- Tests: V15
- Touches: iOS Settings·AccountDelete·BookDetail 화면, `docs/common/screens.md`
- Risk: none
- Size: S
- 처음 생기는 것: `toolbar(.hidden, for: .tabBar)` 0줄, screens.md S03·S16 줄

## App-only

- IOS-19~IOS-23 모양: 라이트, 다크, 대비 증가, 가장 큰 글자에서 시안처럼 보이는지, 색 막대가 없는지, "모두 보기" 44pt, VoiceOver 버튼 하나, 밀어 닫기, 탭 바가 목록 끝을 가리지 않는지 (spec "기기에서 볼 것")

## Rejected

- 팔레트를 앱 타깃에 두기: 색은 DesignSystem 토큰과 에셋이 맡음(`ios/CLAUDE.md` 패키지)
- `allReadingBooksText`를 "모두 보기"로 바꾸기: 머지된 LIB-01 V23이 판정. 보이는 글은 새 이름으로 둠
- 탭 바와 문서를 단위 4에 합치기: 시트와 탭 바는 따로 되돌릴 수 있음

## Deferred

- spec Deferred 그대로(시안 보드 옮기기, 표지에 저자)
