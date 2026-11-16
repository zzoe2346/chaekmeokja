# Spec: 서재 ? 버튼과 사용자 가이드 시트

intent: [intent.md](intent.md) · previous: 2026-11-16-ios-qa13-polish (첫 독서 팁 SES-02의 기기 표시 방식), 2026-11-10-ios-library-refresh (서재 툴바)
depends: none
roadmap: none
linear: SEO-102
screens: `GuideA`(틀, 넘김, 점, 버튼), `Page1Options` 1-B, `Page2Options` 2-A, `Page3Options` 3-B, `Page4Options` 4-C — 사용자 가이드 캔버스 https://claude.ai/artifact/KdW9ti7sG2zAhAf8bk9MVD (캔버스 버전 1794849379-85f2). `GuideA` 보드는 4번 카드가 옛 4-A이고 문구가 옛 것이다. 문구는 아래 Design 표, 그림은 `Page*Options`의 고른 안을 따른다

## Design

서버와 API는 바뀌지 않는다. 앱만 바뀐다.

### 화면

- 서재(S03) 툴바 오른쪽, 설정(`gearshape`) 왼쪽에 `Label("가이드", systemImage: "questionmark.circle")` 버튼.
- 누르면 시트 `GuideSheet`가 뜬다(`Features/Guide/`).
  - 위 왼쪽 `Button(role: .close)`, `.accessibilityLabel("닫기")`.
  - 가운데 `TabView(.page(indexDisplayMode: .never))`로 카드 네 장을 옆으로 넘긴다. 그 위에 점 네 개(지금 카드는 긴 캡슐). 점의 읽는 이름 "4장 중 N번째".
  - 아래 `safeAreaBar`에 주 버튼 하나(`dsPrimary(fullWidth: true)`). 1~3장 "다음"(다음 카드로 넘김), 4장은 처음 저절로 뜬 것이면 "시작하기", ? 버튼으로 연 것이면 "닫기". 4장 버튼은 시트를 닫는다.
- 카드 한 장: 위에 그림 판(높이 270, `brandTint` 면, `DSRadius.lg`), 아래 가운데 맞춤 제목(`.title2.bold()`)과 본문(`.body`, `inkSecondary`). 그림은 `accessibilityHidden`. 글자가 커지면 카드가 세로로 스크롤된다. 그림 판 글자는 `.xLarge`에서 멈춘다.
- 그림은 `TimelineView(.animation)`으로 되풀이한다. 동작 줄이기가 켜져 있으면 완성 직전 한 장면(진행 0.85)에 멈춘다.

| 장 | 제목 | 본문 (줄 나눔 그대로) | 그림 |
| --- | --- | --- | --- |
| 1 | 책에 표시하며 읽어요 | 마음에 든 문장에↵형광펜이나 밑줄로 표시해 두세요 | 1-B: 형광펜이 한 줄을 칠하고, 펜이 다른 줄에 밑줄을 긋는다 (주기 3.6초) |
| 2 | 그 쪽을 찍어 두세요 | 독서가 끝나면↵표시한 문장을 뽑아 정리해요 | 2-A: 네 귀퉁이 틀이 쪽을 잡고 흰빛이 번쩍 (2.6초) |
| 3 | 남길 문장을 골라요 | 표시한 문장은 미리 골라져 있고,↵추천 문장도 더할 수 있어요 | 3-B: 사진에서 문장 카드가 나와 체크되고, 체크 없는 "추천" 카드가 붙는다 (4.4초) |
| 4 | 해보기와 오늘의 문장 | 한 문장이 해볼 일이 되고,↵다시 꺼내 볼 문장이 돼요 | 4-C: 문장 카드에서 두 갈래가 함께 뻗어 왼쪽 "해보기"(`checklist`, "회의에서 질문 하나↵먼저 하기"), 오른쪽 "오늘의 문장"(`bell`, "알림으로 다시 꺼내 보기") 카드 (4.8초) |

### 처음 한 번

- `GuideStore`(`UserDefaults` 키 `hasSeenGuide`)가 이 기기에서 가이드를 띄운 적이 있는지 갖는다. `FirstPhotoStore`와 같은 모양이다.
- `LibraryModel.onAppear()`에서 표시가 없고 다른 화면이 덮고 있지 않으면 표시를 켜고 시트를 연다(`guideOpensFirstTime = true`).
- 닫히면(`guideDidDismiss()`) 처음 뜬 것이었을 때만 `guideHintCount`를 1 늘린다. ? 버튼 아이콘이 `.symbolEffect(.bounce, options: .repeat(2), value: guideHintCount)`로 두 번 튄다.
- ? 버튼(`openGuide()`)은 표시와 상관없이 늘 연다. `guideOpensFirstTime = false`.

### 문서

- `docs/common/screens.md`
  - 3줄: S02가 MVP에서 빠졌다는 말을 지우고, 만드는 화면 수를 17개로 고친다.
  - 13줄: "온보딩은 별도 화면 없이…"를 "처음 서재에서 사용자 가이드 시트(S02)를 한 번 띄우고, 서재 ? 버튼으로 다시 본다. 첫 독서 팁(SES-02)은 그대로"로 고친다.
  - S02 줄: 이름 "사용자 가이드", 내용 "S03 ? 버튼으로 여는 시트, 이 기기에서 서재가 처음 보이면 한 번 저절로. 카드 네 장(IOS-30, IOS-31)". 알림 권한 문장(ACT-06)은 그대로 둔다.
  - S03 줄: 툴바에 ?(가이드)와 설정이 있다고 더한다.
  - "시안" 표: S02 줄 `GuideA`, `Page1Options`~`Page4Options`와 이 폴더 링크.

## Decisions

- 읽음: `ios/Chaekmeokja/Features/MainTabs/MainTabView.swift` (복습 카드 시트와 세션 전체 화면이 서재 위에 뜨는 곳), `ios/Chaekmeokja/App/AppConfigStore.swift` (로그아웃이 지우는 `UserDefaults` 키)
- 표시는 기기에만 둔다. 로그아웃(`AppModel.logout()`)과 계정 지우기에 지우지 않는다. 계정 단위는 API가 바뀌어 하지 않는다 (사람, intent Q2. SES-02와 같은 방식)
- 표시는 시트를 띄우는 순간 켠다. 넘기다 앱이 꺼져도 다시 저절로 뜨지 않는다. 다시 볼 곳(? 버튼)이 늘 있어서다
- 복습 카드(`AppModel.reviewCard`)나 세션 화면(`AppModel.presentedSession`)이 떠 있으면 저절로 뜨지 않고 표시도 켜지 않는다. 그것이 닫혀 서재가 드러나면 그때 뜬다. 알림을 눌러 앱을 연 기존 사용자에게 두 시트가 겹쳐 하나가 안 뜨고 `isGuidePresented`가 true로 남아 ? 버튼까지 안 듣는 것을 막는다. `LibraryModel`은 이를 `isSignedIn`처럼 닫힘 값 `isCovered: @MainActor () -> Bool`(기본 `{ false }`)로 받고, 덮개가 걷히면 화면이 `presentGuideIfFirstTime()`을 다시 부른다
- `GuideStore`의 기본값은 `GuideStore(defaults: .standard)`다. 값을 보는 테스트는 따로 만든 `UserDefaults(suiteName:)`를 넘긴다. 다른 서재 테스트가 테스트 앱의 `.standard`에 표시를 남기는 것은 그대로 둔다(SES-02와 같음)
- 4장 버튼 이름을 처음과 다시 보기에 따라 나눈다. 처음에는 앱을 시작하는 순간이라 "시작하기", 다시 볼 때는 하는 일을 그대로 "닫기"(design-system.md "말투": 버튼은 동작을 그대로 말한다)
- 그림 크기·위치 숫자(판 높이 270, 그림 좌표 220×180, 주기)는 정책 값이 아니라 모양 값이라 코드에 둔다. 모서리는 `DSRadius` 토큰만 쓴다(IOS-26 V13)
- 그림 판은 `.dynamicTypeSize(...xLarge)`로 묶는다. 그림 속 글자는 꾸밈이고 읽는 이름이 없어서다. 제목과 본문은 묶지 않는다
- 넘김("다음"이 다음 장, 마지막 장은 닫기), 주 버튼 이름, 그림 진행값(동작 줄이기면 0.85)은 뷰 밖에서 부를 수 있는 `static` 함수로 뺀다. 뷰를 띄우지 않고 테스트로 보기 위해서다(V8, V11, V12)
- `isCovered`는 `MainTabView`가 `static func libraryIsCovered(_ appModel: AppModel) -> Bool`(`reviewCard != nil || presentedSession != nil`)로 넘긴다. `reviewCardBinding`처럼 static이라 V13이 뷰 없이 본다. 덮개가 걷히는 것은 `LibraryView`가 같은 값의 `onChange`로 보고 `presentGuideIfFirstTime()`을 부른다(V13)
- 화면 문구에 마침표를 찍지 않는다. 본문은 한 문장이다(design-system.md "마침표")
- 로그·이벤트에 남기는 것이 없다 (위험: 데이터노출, 묻지 않음)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CloseAndTitleSourceTests.swift` "IOS-27 V17 Features 소스의 닫기 버튼 → Button(role: .close) 8번, …" (새 동작: V6. 닫기가 9번이 된다)
- 참고 구현: 브랜치 `claude/library-user-guide-talk-f4dcd6` 커밋 8e36bca (사람이 폰에서 보고 정한 시험 구현. 머지하지 않는다. 그림 코드는 가져다 써도 된다. `GUIDE V1~V3` 테스트 이름은 이 spec의 ID로 바꾼다)
- Dependencies: none

## Verify

- V1 (IOS-31) 빈 `UserDefaults`에서 `LibraryModel.onAppear()` → `isGuidePresented` true, `guideOpensFirstTime` true, `GuideStore.hasSeenGuide` true / 같은 `UserDefaults`로 새 `LibraryModel`의 `onAppear()` → `isGuidePresented` false
- V2 (IOS-31) `AppModel.logout()` 뒤 같은 `UserDefaults` → `hasSeenGuide` true. 대조군: 다른 빈 `UserDefaults`(새 설치) → 새 모델 `onAppear()`에서 `isGuidePresented` true
- V3 (IOS-31) `isCovered`가 true일 때 `onAppear()` → `isGuidePresented` false, `hasSeenGuide` false / `isCovered`를 false로 바꾸고 `presentGuideIfFirstTime()` → `isGuidePresented` true, `guideOpensFirstTime` true, `hasSeenGuide` true. 대조군: 표시가 이미 켜진 `UserDefaults`에서 덮개가 걷힘 → `isGuidePresented` false
- V4 (IOS-31) 처음 뜬 가이드를 닫음(`isGuidePresented = false`, `guideDidDismiss()`) → `guideHintCount` 1, `guideOpensFirstTime` false. 대조군: 표시가 켜진 `UserDefaults`에서 `openGuide()` 뒤 닫음 → `guideOpensFirstTime` false였고 `guideHintCount` 0
- V5 (IOS-30) 표시가 켜진 `UserDefaults`에서 `openGuide()` → `isGuidePresented` true, `guideOpensFirstTime` false / `openGuide()`를 두 번 연달아 → 여전히 true, `guideHintCount` 0
- V6 (IOS-30) `LibraryView.swift`에 `Label("가이드", systemImage: "questionmark.circle")` 1번, `.symbolEffect(.bounce, options: .repeat(2), value: model.guideHintCount)` 1번, `Button("설정", systemImage: "gearshape")` 1번(지금도 맞음: 설정 버튼은 그대로), `Label("가이드"`의 위치가 `Button("설정", systemImage: "gearshape")`보다 앞. Features 소스의 `Button(role: .close)` 9번, 그 줄부터 3줄 안에 `.accessibilityLabel("닫기")`가 없는 곳 0번. 대조군: `GuideSheet.swift`에 `.accessibilityLabel("닫기")` 1번
- V7 (IOS-30) `GuidePage.all` → 4개, 차례대로 제목 "책에 표시하며 읽어요", "그 쪽을 찍어 두세요", "남길 문장을 골라요", "해보기와 오늘의 문장", 본문은 Design 표의 글자와 줄 나눔(`\n`) 그대로. 네 본문 모두 `.`로 끝나지 않음
- V8 (IOS-30) 주 버튼 이름: 1~3장 "다음" / 4장 처음(`isFirstTime` true) "시작하기" / 4장 다시 보기(false) "닫기". `GuideSheet`가 이 이름을 `GuidePage` 차례와 `isFirstTime`으로 정하는 함수(예: `GuideSheet.buttonTitle(page:isFirstTime:)`)로 본다
- V9 (IOS-30) `GuideSheet.swift`에 `accessibilityReduceMotion` 1번 이상, `TimelineView(.animation` 1번 이상, `cornerRadius: ` 뒤에 숫자 0번. 대조군: 같은 셈으로 `DSRadius.` 1번 이상
- V10 (IOS-30) `GuideSheet.swift`의 점 읽는 이름 `"4장 중 \(` 1번, 그림 판 `.accessibilityHidden(true)` 1번 이상
- V11 (IOS-30) 넘김 동작(`GuideSheet.next(page:)` 같은 함수): 0장에서 다음 → 1장, 닫힘 0번 / 2장에서 다음 → 3장 / 3장(마지막)에서 다음 → 3장 그대로, 닫힘 1번
- V12 (IOS-30) 그림 진행값(`LoopingIllustration.progress(elapsed:period:reduceMotion:)` 같은 함수): reduceMotion true면 elapsed 0, 1.3, 2.9초 모두 0.85 / false면 elapsed 0은 0, period의 절반은 0.5(0.85와 다름)
- V13 (IOS-31) 덮개 연결: `reviewCard`가 있는 `AppModel`에서 만든 서재 모델의 `isCovered()` true / `presentedSession`만 있어도 true / 둘 다 nil이면 false. `LibraryView.swift`에 `presentGuideIfFirstTime()` 부름 1번 이상
- V14 (IOS-30, IOS-31) `docs/common/screens.md`에 "사용자 가이드" 1번 이상, "17개" 1번, S03 줄에 "가이드" 1번 이상. 대조군: "온보딩은 별도 화면 없이" 0번, S02 줄에 "MVP 제외" 0번

## Deferred

- 캔버스 `GuideA` 보드를 4-C와 최종 문구로 고치기. 구현은 Design 표를 따르므로 막지 않는다
- 라이트·다크·대비 증가·가장 큰 글자에서 그림 판이 어떻게 보이는지는 테스트로 보지 않는다. `/ship` 전 사람이 폰에서 본다(design-system.md "확인 체크리스트")
