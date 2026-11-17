# Plan: 되짚어 보기 문장 묶기를 버튼 하나로

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- 펼친 목록의 자동 묶기는 `PhotoSelection.tap(_:)`이 이웃 범위와 합치는 코드, 알림 띠는 `ReviewModel.tapSentence`의 `mergeNotice`와 `ReviewView`의 `.overlay(alignment: .bottom)` `mergeBanner`에 있다. 이음 칸(`joinSlot`·`ReviewJoin.shows`)과 나누기 캡슐은 `2026-11-17-ios-review-motion`(#413~#416)이 만들었다. 진행 중인 PR은 #393(도구, 겹치지 않음)뿐.
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/ReviewOtherSentencesTests.swift`, `ReviewBundleTests.swift`, `ReviewRowMotionTests.swift`, `ReviewMotionDocTests.swift` (폴더 없는 PR, /build가 연다)

## Shape

- 모델: `PhotoSelection.tap(_:)`은 한 문장 범위만 넣는다. `ReviewModel.tapSentence(idx:)`는 `changeCurrent { $0.tap(idx) }`만. `MergeNotice`, `mergeNotice`, `notifiedMergePhotos`, `keepApart()`, `dismissMergeNotice()`는 없어진다.
- 화면: `mergeBanner(_:)`와 그 overlay가 없어진다. `joinButton`은 `Label("묶기", systemImage: "link")` + `.background(DSColor.surface, in: Capsule())`. 나누기 캡슐은 `Label("나누기", systemImage: "scissors")`.
- 공개 이름은 그대로: `ReviewModel.join(_:_:)`, `cut(_:after:)`, `pageRows`, `ReviewJoin.shows(left:leftSelected:right:rightSelected:)`.
- 문서: `design-system.md` SelectRow, `open-questions.md` B1 줄, `events.md` `group\_joined`.

## Verify

- 전체(`ios/`에서): `rm -rf build/test.xcresult; timeout 1800 xcodebuild test -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -testPlan Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build/DerivedData -resultBundlePath build/test.xcresult -skipPackagePluginValidation`
- 단위별: 위 명령에 그 단위 테스트 스위트의 `-only-testing:ChaekmeokjaTests/<스위트>`
- 포맷: `swift format lint --strict --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages`

## Units

### 1. 펼친 목록에서 누른 문장만 골라짐
- Branch: review-tap-single
- Depends on: none
- Done when: REV-14
- Tests: V1, V2, V3, V8
- Touches: 앱 타깃 Review 화면 모델과 화면
- Risk: none
- Size: M

### 2. 묶기·나누기 캡슐이 같은 모양
- Branch: review-capsule-look
- Depends on: 1
- Done when: REV-04, REV-05
- Tests: V4, V5, V6, V7
- Touches: 앱 타깃 Review 화면(+ 화면 모델·줄 규칙 주석)
- Risk: none
- Size: S

### 3. 문서가 한 규칙을 적음
- Branch: review-grouping-docs
- Depends on: 2
- Done when: IOS-32
- Tests: V9, V10, V11
- Touches: docs/design, docs/common, docs/open-questions
- Risk: none
- Size: S

## App-only

- 폰·시뮬레이터에서 펼친 목록 옆 문장 누르기 → 따로 골라지고 "묶기"가 보이는지, 캡슐 두 개가 같은 모양인지 눈으로 본다.
- 큰 글자·다크·대비 증가에서 아이콘이 붙은 캡슐이 44pt 칸을 넘치지 않는지(spec Deferred, `design-system.md` "확인 체크리스트").

## Rejected

- 단위 1과 2를 하나로: 동작 바뀜(REV-14)과 모양 바뀜(REV-04·05)은 따로 되돌릴 수 있게 나눈다.
- 문서를 각 단위에 나눠 넣기: V9~V11이 한 문서 묶음을 보고, 문서 검사 테스트가 한 층에서 처음 실패해야 한다.

## Deferred

- spec Deferred 그대로(옛 "다시 합치기" 코드 정리, 0.2초 겹침, 캔버스 보드, 큰 글자 확인).
