# Plan: iOS 디자인 시스템 컴포넌트 7종

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- `ios/Packages/DesignSystem`에는 `DesignSystem.moduleName` 상수와 그 테스트뿐이다(IOS-01, #151). 앱 `RootView`는 빈 `NavigationStack`.
- 열린 PR #155~#158(OpenAPI)은 `server/`·`docs/`만 고쳐 겹치지 않는다. 먼저 머지할 PR 없음.

## Shape
- 토큰: `DSColor`(`Color` 정적 값 15개)와 `DSColorToken: String, CaseIterable`(이름 = `tokens.json` 이름, `uiColor`로 `UIColor`를 꺼냄). `DSSpacing.s1`~`s8`·`tapMin`, `DSRadius.sm`·`md`·`lg`, `SentenceStyle`(`quoteHero`·`sentence`·`sentenceMuted`·`body`, `font`·`lineSpacing`).
- 커스텀 색 6개는 `Resources/Colors.xcassets`(라이트·다크·대비 증가 4값), `Package.swift`에 리소스 추가.
- 버튼: `View.dsPrimary()`·`dsSecondary()`·`dsGlass(prominent:)` modifier와 모양 값 `DSButtonKind.shape`.
- 컴포넌트마다 뷰 밖의 순수 값 `Parts`(보일 글자, 심볼 이름, 면 색 토큰, 누를 곳과 동작)를 두고 뷰는 그 값만 그린다. 테스트는 `Parts`와 `sizeThatFits`를 본다.
- 컴포넌트 보기: `ComponentGallery`(`#if DEBUG`), 칸 목록 `ComponentGallery.sections`. 앱 `RootView`에 `#if DEBUG` 툴바 버튼.

## Verify
- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`xcodebuild test … -testPlan Chaekmeokja`).
- 단위별: 같은 테스트 명령에 `-only-testing:DesignSystemTests/<스위트>`.

## Units

### 1. 토큰을 이름으로 쓴다
- Branch: tokens
- Depends on: none
- Done when: IOS-02
- Tests: V1, V2, V3, V4
- Touches: DesignSystem 패키지 Tokens, Resources, Package.swift
- Risk: none
- Size: M

### 2. 버튼과 문장 카드
- Branch: button-sentence-card
- Depends on: 1
- Done when: IOS-03, IOS-04
- Tests: V5, V6, V22, V7, V8, V9
- Touches: DesignSystem 패키지 Components
- Risk: none
- Size: M

### 3. 되짚어 보기 부품 (선택 행, 사진 셀, 진행 표시)
- Branch: review-parts
- Depends on: 2
- Done when: IOS-05, IOS-06, IOS-07
- Tests: V10, V11, V12, V13, V14, V23, V15, V16
- Touches: DesignSystem 패키지 Components
- Risk: none
- Size: M

### 4. 해보기 카드와 안내 카드
- Branch: action-warning-card
- Depends on: 3
- Done when: IOS-08, IOS-09
- Tests: V17, V18, V24, V19, V25
- Touches: DesignSystem 패키지 Components
- Risk: none
- Size: M

### 5. 컴포넌트 보기
- Branch: component-gallery
- Depends on: 4
- Done when: IOS-10
- Tests: V20, V21
- Touches: DesignSystem 패키지 Gallery, 앱 App(RootView)
- Risk: none
- Size: S

## App-only
- IOS-10 출시 빌드에 컴포넌트 보기와 툴바 버튼이 없다: 단위 5에서 Release 빌드 산출물에 `ComponentGallery` 기호가 없는지 `nm`으로 보고 report.md에 적는다.
- IOS-03~09 모양(라이트·다크·대비 증가·가장 큰 글자, 버튼 글자 잘림): 사람이 시뮬레이터 컴포넌트 보기에서 본다.

## Rejected
- ViewInspector 같은 뷰 탐색 라이브러리: spec `Dependencies: none`. 대신 `Parts` 순수 값으로 누를 곳과 글자를 본다.
- 컴포넌트마다 층 하나(7층): 층이 많고 서로 작다. 쓰이는 화면 묶음으로 넷에 담았다.

## Deferred
- spec Deferred 그대로(3문장 이상 나누기, 다시 합치기, 직접 입력 시트, 앱 아이콘, 40자·90자 조정).
