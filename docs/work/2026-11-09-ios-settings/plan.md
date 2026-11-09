# Plan: 설정 화면과 로그아웃·계정 삭제

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- ①·②·④가 `AppModel.logout()`(지금은 큐 `removeAll()` 뒤 `authAPI.logout()`, 막기 없음), `handle(.loggedOut)`, `PushRegistrar`(`NotificationAuthorizing`, `RemoteNotificationRegistering.unregisterForRemoteNotifications`, `DeviceIdentity.deviceId`는 읽으면 만든다), `UploadQueue.pendingCount()`·`removeAll()`, `AppLinks.url(forInfoKey:)`, 서재 툴바(DEBUG "컴포넌트 보기")를 남겼다.
- 패키지 `MeAPI.me()`는 `id`·`agreements`만 읽는다. `AppConfig`에 `reviewTimeStepMinutes`·`deletionReasonMaxLength`가 없다(서버 `/app-config`에는 있다). 생성 클라이언트에 `meChangeSettings`·`deviceUnregister`·`meDelete`가 있다. 진행 중인 관련 PR 없음.
- 고칠 머지된 테스트 없음: `git grep logout()`로 본 CAP-05 V43(큐 빔), RVW-01 V55, AUTH-01 테스트는 막기·해제를 더해도 판정이 같다.

## Shape
- 패키지 `APIClient/Features/`: `Me`에 `providers`, `emailMasked`, `settings: UserSettings`(`reviewEnabled`, `reviewTime`, `hidePreview`) 칸(기본값 있는 init, 옛 init 유지). 새 프로토콜 `SettingsAPI.updateSettings(_ change: SettingsChange) -> UserSettings`, `DeviceUnregisterAPI.unregister(deviceId:)`, `AccountDeleteAPI.deleteAccount(reason: DeletionReason?)`·`discardTokens()`. `AppConfig.reviewTimeStepMinutes?`·`deletionReasonMaxLength?`
- 앱 `Features/Settings/`: `SettingsModel`(`load()`, `setReviewEnabled(_:)`, `setHidePreview(_:)`, `pickTime(_:)`·`closeTimePicker()`, `sceneBecameActive()`, `requestLogout()`·`confirmLogout()`·`cancelLogout()`, `openTerms/Privacy/Support()`, `banner`, `logoutBlockedCount`), `SettingsView`, `ReviewTimePicker`(`ReviewTime` 12시간 표기·24시간 문자열 바꾸기)
- 앱 `Features/AccountDelete/`: `AccountDeleteModel`(`reason`, `otherText`, `requestDelete()`, `confirmDelete()`, `pendingPhotoCount`, `banner`), `DeleteReasonView`
- `AppModel.logout() -> LogoutResult`(`.done`, `.blocked(count)`, `@discardableResult`), `AppModel.finishAccountDeletion()`, `DeviceIdentity.savedDeviceId`(만들지 않고 읽기), `AppRoute.settings`·`.accountDelete`, `LibraryModel.openSettings()`
- Info.plist `SupportURL`

## Verify
- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`timeout 1800`, `-derivedDataPath build/DerivedData`)
- 단위별: 같은 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>` 또는 `-only-testing:APIClientTests/<스위트>`

## Units

### 1. 서재에서 설정을 열고 계정과 도움말을 본다
- Branch: settings-screen
- Depends on: none
- Done when: SET-03, SET-06
- Tests: V1, V2, V2b, V3, V4, V5
- Touches: APIClient Features(MeAPI 칸), 앱 Features(Library 툴바, MainTabs 경로, Settings 새), Config(Info.plist `SupportURL`)
- Risk: none
- Size: M
- 처음 생기는 것: `LibraryModel.openSettings()`, `AppRoute.settings`, `SettingsModel.load()`와 화면 값(공급자 문구, 이메일, "오후 9:00", 시간 줄 누르기 가능 여부), 링크 열기

### 2. 미리보기 숨기기와 알림 끄기가 서버에 차례로 저장된다
- Branch: settings-change
- Depends on: 1
- Done when: SET-02, SET-01(끄기, 실패 되돌림)
- Tests: V8, V10, V11, V11b, V14
- Touches: APIClient Features(SettingsAPI 새), 앱 Features(Settings)
- Risk: 동시성
- Size: M
- 처음 생기는 것: `SettingsAPI.updateSettings`, `setHidePreview`, `setReviewEnabled(false)`, 요청 줄 세우기, 실패 띠

### 3. 알림을 켜면 권한을 묻고 등록하고, 꺼진 권한은 띠로 알린다
- Branch: notification-permission
- Depends on: 2
- Done when: SET-01(켜기, 권한, `v2-SettingsBlocked` 위 띠)
- Tests: V6, V7, V8b, V9
- Touches: 앱 Features(Settings, Push), App(AppModel이 SettingsModel에 권한·등록 넘기기)
- Risk: 데이터노출
- Size: M
- 처음 생기는 것: `setReviewEnabled(true)`의 권한 분기, `timeZone` 칸, `sceneBecameActive()`, 권한 띠

### 4. 알림 시간을 단위에 맞춰 고른다
- Branch: review-time-picker
- Depends on: 3
- Done when: SET-01(시간 고르기)
- Tests: V12, V12b, V13, V13b
- Touches: APIClient Features(AppConfig 칸), 앱 Features(Settings 시간 휠)
- Risk: none
- Size: S
- 처음 생기는 것: `AppConfig.reviewTimeStepMinutes`, `ReviewTime`, `pickTime`·`closeTimePicker`

### 5. 로그아웃이 이 기기의 푸시를 끄고, 안 올라간 사진이 있으면 막힌다
- Branch: logout
- Depends on: 4
- Done when: SET-04
- Tests: V15, V16, V17, V18, V19, V20, V20b, V21
- Touches: APIClient Features(DeviceUnregisterAPI 새), App(AppModel `logout`·`handle`), 앱 Features(Push `savedDeviceId`, Settings 확인 시트·막힘 알림)
- Risk: 데이터노출, 작업유실, 동시성
- Size: M
- 처음 생기는 것: `LogoutResult`, 기기 해제, 원격 알림 해제, `requestLogout`·`confirmLogout`·`cancelLogout`. V18은 `SettingsModel.confirmLogout()`을 거쳐 확인한다(지금 `AppModel.logout()`도 캐시를 지우므로)

### 6. 사유를 고르고 두 번 확인해 계정을 지운다
- Branch: account-delete
- Depends on: 5
- Done when: SET-05
- Tests: V22, V23, V23b, V24, V25, V26, V27, V28, V29, V30
- Touches: APIClient Features(AccountDeleteAPI 새, AppConfig 칸), App(AppModel `finishAccountDeletion`), 앱 Features(AccountDelete 새, Settings, MainTabs 경로)
- Risk: 인증, 데이터노출, 작업유실
- Size: M
- 처음 생기는 것: `AccountDeleteAPI`, `AccountDeleteModel`, `AppModel.finishAccountDeletion()`, `AppConfig.deletionReasonMaxLength`

## App-only
- 라이트·다크·큰 글자에서 S17·사유 화면 모양, 탭 바 숨김, 휠의 실제 손맛(시안 대조)
- 실제 시스템 권한 창과 "설정 열기"가 앱 알림 설정을 여는지

## Rejected
- 기존 `MeAPI`·`DevicesAPI`·`AuthAPI`에 요구를 더하기: 머지된 테스트 가짜가 그 프로토콜을 따라 컴파일이 깨진다. 새 프로토콜로 둔다.
- 로그아웃 막기를 화면에만 두기: spec Decisions대로 `AppModel.logout()` 안.

## Deferred
- `SupportURL` 실제 주소, 로그아웃 확인 시트 시안(spec Deferred)
