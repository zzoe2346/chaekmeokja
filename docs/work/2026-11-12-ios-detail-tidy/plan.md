# Plan: 책 상세 독서 시작, 문장 상세 정리, 고치기 문구, 세션 배경

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- S15 `BookDetailModel`·`BookDetailView`에는 시작 버튼이 없다. 시작은 서재 `LibraryModel.startReading` → `BookPickerModel.start`(201·409 → `onStarted`)만 한다. 세션 화면은 `AppModel.presentSession` 하나가 띄운다.
- S13 문장 카드 아래 "직접 고치기"·"AI로 고치기", `AIFixSheet`와 모델의 AI 상태가 있다. S05·S08은 배경을 깔지 않고, `SessionFlowView`는 `.push(from: .trailing)`.
- 먼저 머지: #300 (고칠 머지된 테스트 `AIFixTests.swift`, `AIFixFakes.swift`, `HighlightDetailTests.swift` 메뉴 두 줄. 폴더 없는 PR, 사람 "머지해")

## Shape

- `BookDetailModel` init에 `sessionStartAPI: any SessionStartAPI = NoSessionStartAPI()`, `presentSession: @escaping @MainActor (SessionRoute) -> Void = { _ in }`(맨 뒤). 새 이름: `startReadingTitle: String`, `canStartReading: Bool`, `startReadingError: String?`, `startReading() async`, `sessionDidClose() async`. `isMenuEnabled`·`isBusy`가 시작 요청도 센다.
- `BookDetailView`: 목록에 `.safeAreaInset(edge: .bottom) { startReadingBar }`, `.onChange(of: appModel.presentedSession == nil)` → `sessionDidClose()`.
- `HighlightDetailModel.MenuItem.editText`. AI 이름은 모두 지운다(spec Design 목록). `AIFixSheet.swift` 지움.
- 소스 대조 테스트는 `TabBarKeptTests`처럼 `#filePath`에서 `ios/`(문서는 저장소 루트의 `docs/`)를 찾아 읽는다.

## Verify

- 단위별: `xcodebuild test … -only-testing:ChaekmeokjaTests/<스위트>` (`ios/CLAUDE.md` 명령에 `-derivedDataPath build/DerivedData`, `timeout 1800`)
- 전체: `ios/CLAUDE.md` 포맷 검사와 테스트 명령

## Units

### 1. 책 상세에서 바로 독서 시작
- Branch: book-detail-start
- Depends on: none
- Done when: LIB-07
- Tests: V1, V2, V3, V4, V5, V6, V7, V15, V16
- Touches: 앱 BookDetail 화면 모델·뷰
- Risk: 중복
- Size: M

### 2. 문장 상세의 고치기를 더 보기 메뉴로, AI로 고치기 지움
- Branch: highlight-menu
- Depends on: 1
- Done when: MY-05
- Tests: V8, V9, V10
- Touches: 앱 HighlightDetail 화면 모델·뷰·시트
- Risk: none
- Size: S

### 3. 고치기 문구 통일과 문서
- Branch: fix-wording
- Depends on: 2
- Done when: MY-05, REV-10
- Tests: V11, V12, V17
- Touches: 앱 시트 문구(HighlightDetail, BookDetail, ActionSuggest, Review), `docs/design/design-system.md`, `docs/common/screens.md`
- Risk: none
- Size: S

### 4. 세션 화면 배경 통일과 크로스페이드
- Branch: session-background
- Depends on: 3
- Done when: SES-02, SES-03
- Tests: V13, V14
- Touches: 앱 Session·Reading·Review 뷰
- Risk: none
- Size: S

## App-only

- 떠 있는 버튼이 목록 마지막 줄을 가리지 않음, 라이트·다크·아주 큰 글자에서 버튼 모양(시뮬레이터 QA)
- 세션 단계 전환이 크로스페이드로 보임, 배경 이음새 없음(시뮬레이터·실기기 QA)
- 세션이 끝나 S15로 돌아오면 칩이 "읽는 중"으로 보임(시뮬레이터 QA, 서버 필요)

## Rejected

- 문서 변경을 단위마다 나누기: screens.md 한 파일을 세 층이 고치면 rebase가 부딪힌다. 단위 3에 모은다.
- "문장 고치기"를 뷰에만 고정 버튼으로: 메뉴 순서를 테스트로 판정할 수 없다(spec Decisions).

## Deferred

- spec Deferred 그대로(SEO-57, 기존 보드 고치기).
