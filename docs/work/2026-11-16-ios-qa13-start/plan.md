# Plan: 앱 시작 길 고치기 (QA13-03, QA13-16, QA13-05)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `AppModel.start()`는 `/app-config`, 토큰 확인, `routeSignedIn`(`GET /me`)을 차례로 부르고 제한 시간이 없다(`URLSessionTransport()` 기본 60초). `RootView`의 `.launching`은 `ProgressView()`만 그린다. `AgreementView`에는 나갈 길이 없다.
- `AppModel.logout()`이 `LogoutResult`(`.done`, `.blocked(count:)`, `.ignored`)를 돌려준다. 설정 화면이 이미 이 결과로 알림을 띄운다.
- 열린 PR: #387(polish 폴더의 머지된 테스트 고침). 이 폴더와 파일이 겹치지 않는다. 먼저 머지할 PR 없음.

## Shape

- 앱 타깃 `App/LaunchTimeout.swift`: 5초 상수와 `LaunchTimeout.run(clock:operation:)`(작업과 타이머를 `withThrowingTaskGroup`으로 경주, 시간이 지나면 작업을 취소하고 `APIError.network`).
- `AppModel.init(…, launchClock: any Clock<Duration> = ContinuousClock())`. `start()`의 `appConfig()`와 `routeSignedIn`의 `me()`만 `LaunchTimeout.run`을 지난다.
- 새 화면 `Features/Launch/LaunchingView`. `LaunchFailedView`는 문구만.
- `AgreementModel`: `cancel()`, `isCancelling`, `canCancel`, 막힌 수 `logoutBlockedCount: Int?`와 알림 문구. `canStart`에 `!isCancelling`을 더한다.
- 서버, 패키지(`APIClient`), 다른 모듈은 바꾸지 않는다.

## Verify

- iOS: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트(`-derivedDataPath build/DerivedData`, `timeout 1800`). 단위별은 `-only-testing:ChaekmeokjaTests/<테스트 파일>`

## Units

### 1. 시작 요청이 5초 안에 답하지 않으면 다음 길로 간다
- Branch: launch-timeout
- Depends on: none
- Done when: IOS-17 (더함), AUTH-02 (더함)
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V16
- Touches: iOS App(`AppModel`, 새 도우미)
- Risk: 자원소모, 인증
- Size: M

### 2. 시작 확인 중과 실패 화면이 앱 모양이다
- Branch: launch-screens
- Depends on: none
- Done when: IOS-17 (실패 문구), IOS-29
- Tests: V9, V10
- Touches: iOS App(`RootView`), Launch 화면
- Risk: none
- Size: S

### 3. 동의 화면에서 취소하고 로그인으로 돌아간다
- Branch: agreement-cancel
- Depends on: none
- Done when: AUTH-04 (더함)
- Tests: V11, V12, V13, V14, V15
- Touches: iOS Agreement 화면
- Risk: 동시성, 작업유실
- Size: M

## App-only

- 시작 화면과 `LaunchingView`의 그림 자리가 픽셀까지 맞는지, 다크 모드 바탕(스크린샷)
- 실기기 비행기 모드·느린 망에서 5초가 짧지 않은지(spec Deferred)

## Rejected

- 제한 시간을 `APIClient` 패키지나 `URLSessionTransport`에 걸기: 모든 요청이 5초에 끊긴다(spec V7)
- 취소를 제한 시간 단위에 합치기: 서로 기다리지 않고 바꾸는 화면이 달라 따로 테스트할 수 있다

## Deferred

- spec Deferred 그대로(실기기 5초 확인, 그림 자리 스크린샷, 첫 가입 뒤 취소로 남는 빈 계정)
