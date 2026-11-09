# Plan: 해보기 제안과 독서 완료 요약 화면

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `SessionFlowView`의 `.action`·`.summary`는 `SessionPlaceholderView`. `LibraryModel.openPending`의 `.action`은 아무것도 하지 않음. 서버 ACT API는 머지됨.
- S17의 권한 판단(`SettingsModel.permissionGranted`, private)과 `ReviewTimePicker`(`SettingsModel`을 받음)는 설정에 묶여 있음. `SettingsChange`에 `notificationAsked`, `AppConfig`에 `maxRegenerations` 없음. 열린 PR 없음.
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/PendingOpenTests.swift` (폴더 없는 PR, /build가 연다)

## Shape

- `Features/Settings/`: `NotificationPermission.granted(_ authorizer:) async -> Bool`(설정과 S11이 함께 씀), `ReviewTimeWheel(time: Binding<ReviewTime>, minuteOptions: [Int])`. `ReviewTimePicker`는 그 위에 얹음
- `APIClient`: `SettingsChange.notificationAsked`(init 마지막, 기본 nil), `AppConfig.maxRegenerations: Int?`, 새 프로토콜 `ActionSuggestionAPI`(`suggestions`, `regenerate`, `finish`), `SessionSummaryAPI`(`summary`)
- `Features/ActionSuggest/`: `ActionSuggestModel`(상태 `loading`·`proposed`·`inProgress`·`unavailable`·`failed`, 카드 `cards`, 고른 것, `saveTitle`, `regenerationText`, `banner`), `ActionSuggestView`, `ActionEditSheet`
- `Features/Summary/`: `SummaryModel`(요약, 책 제목, `readTimeText`, 알림 묻기 상태), `SummaryView`, `NotifyAskSheet`
- `SessionFlowView`가 두 화면을 그리고 `SessionPlaceholderView`를 지움. `LibraryModel.openPending(.action)` → `presentSession(.action)`

## Verify

- 전체: `cd ios && rm -rf build/test.xcresult && timeout 1800 xcodebuild test -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -testPlan Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17' -resultBundlePath build/test.xcresult -derivedDataPath build/DerivedData -skipPackagePluginValidation`
- 포맷: `cd ios && swift format lint --strict --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages`
- 단위별: 위 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>`(패키지 테스트는 `APIClientTests/<스위트>`)

## Units

### 1. 설정의 권한 묻기와 시간 휠을 함께 쓰게 꺼냄
- Branch: settings-share
- Depends on: none
- Done when: (SET-01 회귀, ACT-06 준비)
- Tests: V36, V37
- Touches: iOS Settings 화면, APIClient Settings
- Risk: none
- Size: S
- 처음 생기는 것: `SettingsChange.notificationAsked`, `NotificationPermission.granted`. V36은 `notificationAsked == nil`을 이 이름으로 확인

### 2. 해보기 제안을 불러와 보이고, 닫고, 서재에서 다시 엶
- Branch: action-load
- Depends on: 1
- Done when: ACT-01, ACT-04(첫 제안 503), ACT-07
- Tests: V1, V2, V3, V4, V5, V6, V7, V20, V21
- Touches: iOS ActionSuggest(새), Session, Library, APIClient(새 API 두 개)
- Risk: 동시성
- Size: M
- 처음 생기는 것: `ActionSuggestModel` 불러오기 상태와 카드, 머리 글, `.action` 경로의 S10, 서재 action 줄 열기

### 3. 제안을 골라 저장하거나 넘기고, 문구를 고침
- Branch: action-finish
- Depends on: 2
- Done when: ACT-02(저장·넘기기), ACT-03
- Tests: V8, V9, V10, V11, V12, V13, V13b, V14, V14b, V15, V15b, V38
- Touches: iOS ActionSuggest, APIClient ActionSuggestion
- Risk: 중복, 데이터노출
- Size: M
- 처음 생기는 것: 고르기, `saveTitle`, `finish`와 `Idempotency-Key`, `ActionEditSheet`, 띠

### 4. 다시 제안받기
- Branch: action-regenerate
- Depends on: 3
- Done when: ACT-02(다시 제안), ACT-04(다시 제안 503), ACT-07(같은 남은 횟수)
- Tests: V16, V17, V18, V18b, V19, V20b
- Touches: iOS ActionSuggest, APIClient ActionSuggestion·AppConfig
- Risk: 자원소모
- Size: M
- 처음 생기는 것: `regenerate`, `regenerationText`, `AppConfig.maxRegenerations`

### 5. 독서 완료 요약
- Branch: summary
- Depends on: 2
- Done when: ACT-05
- Tests: V22, V23, V24, V25, V26, V27
- Touches: iOS Summary(새), Session
- Risk: none
- Size: M
- 처음 생기는 것: `SummaryModel`, `readTimeText`, `.summary` 경로의 S11, `SessionPlaceholderView` 지움

### 6. 처음 문장을 남긴 세션에서 알림 시간을 묻기
- Branch: summary-notify
- Depends on: 5
- Done when: ACT-06
- Tests: V26b, V28, V29, V29b, V30, V31, V32, V33, V34, V35
- Touches: iOS Summary, Settings(꺼낸 것 씀)
- Risk: 부분실패, 동시성
- Size: M
- 처음 생기는 것: 알림 묻기 상태, `NotifyAskSheet`. V26b는 다시 받은 요약의 알림 묻기까지 보므로 여기

## App-only

- 시안 모양(카드 체크·배경, 휠 펴기, 시트 모양), 다크·큰 글자에서 깨지지 않음
- 실제 기기의 알림 권한 대화상자와 APNs 등록

## Rejected

- S10과 S11을 한 단위로: 둘 다 M이라 리뷰가 커짐. 경로 연결은 각 단위가 맡음
- 다시 제안을 저장 단위에 넣기: 남은 횟수·503·한도 처리가 따로 커서 나눔

## Deferred

- spec Deferred 그대로(요약의 근거 문장, 고치기 버튼 시안, 상태 보드, 미리 만들기)
