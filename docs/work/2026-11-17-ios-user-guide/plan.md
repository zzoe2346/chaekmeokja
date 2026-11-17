# Plan: 서재 ? 버튼과 사용자 가이드 시트

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- main에는 가이드 관련 코드가 없다. 서재 툴바는 설정 버튼 하나, `LibraryView`는 이미 `AppModel`을 환경으로 받고 `presentedSession == nil`을 `onChange`로 본다. 시험 구현은 브랜치 `claude/library-user-guide-talk-f4dcd6` 커밋 8e36bca(머지하지 않음, 그림 코드는 가져다 쓴다).
- 열린 PR 없음.
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/CloseAndTitleSourceTests.swift` "IOS-27 V17" (폴더 없는 PR, /build가 연다). 판정 줄 `closeCount == 8`이라 옛·새 값(8, 9)을 함께 받는 꼴로 연다(2026-11-16-ios-qa13-polish와 같은 방식, 머지는 사람).

## Shape

- 새 파일 `Features/Guide/`: `GuideSheet(isFirstTime:)`, `GuidePage`(`title`, `body`, `static let all`), `LoopingIllustration`.
  - `static func buttonTitle(page: Int, isFirstTime: Bool) -> String` (GuideSheet)
  - `static func next(page: Int, close: () -> Void) -> Int` (GuideSheet. 마지막 장이면 `close()`를 부르고 같은 장을 돌려준다)
  - `static func progress(elapsed: Double, period: Double, reduceMotion: Bool) -> Double` (LoopingIllustration)
- `GuideStore(defaults:)`: `hasSeenGuide`, `markSeen()`.
- `LibraryModel`: `isGuidePresented`, `private(set) guideOpensFirstTime`, `private(set) guideHintCount`, `openGuide()`, `guideDidDismiss()`, `presentGuideIfFirstTime()`. init 끝에 `isCovered: @escaping @MainActor () -> Bool = { false }`, `guideStore: GuideStore = GuideStore(defaults: .standard)`.
- `MainTabView.libraryIsCovered(_ appModel: AppModel) -> Bool` (static).
- 문서: `docs/common/screens.md` 3줄, 13줄, S02·S03 줄, "시안" 표.
- 다른 모듈에 공개할 것 없음. 서버·워커·패키지 그대로.

## Verify

- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트(`-derivedDataPath build/DerivedData`, `timeout 1800`).
- 단위별: `-only-testing:ChaekmeokjaTests/<테스트 스위트>`.

## Units

### 1. ? 버튼으로 카드 네 장 가이드를 넘겨 본다
- Branch: guide-sheet
- Depends on: none
- Done when: IOS-30, 문서 줄(screens.md)
- Tests: V5, V6, V7, V8, V9, V10, V11, V12, V14
- Touches: iOS Features/Guide(새), Library 화면과 화면 모델, docs/common
- Risk: none
- Size: M

이 단위가 끝나면 처음 생기는 것: `GuideSheet`, `GuidePage.all`, `LoopingIllustration.progress`, `LibraryModel.openGuide()`·`guideDidDismiss()`·`guideHintCount`(아직 늘 0), 툴바 ? 버튼, 닫기 9번, screens.md 새 줄.

### 2. 처음 서재에서 가이드가 한 번 저절로 뜬다
- Branch: guide-first-time
- Depends on: 1
- Done when: IOS-31
- Tests: V1, V2, V3, V4, V13
- Touches: iOS Features/Guide, Library 화면 모델, MainTabs 화면
- Risk: none
- Size: S

이 단위가 끝나면 처음 생기는 것: `GuideStore`, `LibraryModel`의 `isCovered`·`guideStore` 인자, `presentGuideIfFirstTime()`, 처음 뜬 가이드를 닫으면 `guideHintCount` 1, `MainTabView.libraryIsCovered`.

## App-only

- 그림 네 개가 시안(1-B, 2-A, 3-B, 4-C)처럼 움직이는지, 라이트·다크·대비 증가·가장 큰 글자에서 깨지지 않는지(spec Deferred, 사람이 폰에서 본다)
- ? 버튼이 실제로 두 번 튀는지(`symbolEffect`는 소스 검사만)

## Rejected

- 한 단위로 묶기: 처음 한 번(IOS-31)은 저장·덮개 연결이 따로 테스트되고, ? 버튼만으로도 혼자 쓸 수 있다
- `guideHintCount`를 단위 2에서 만들기: V5·V6이 단위 1에서 이 이름을 본다

## Deferred

- 캔버스 `GuideA` 보드를 최종으로 고치기(spec Deferred)
