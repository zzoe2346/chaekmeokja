# Spec: 앱 시작 길 고치기 (QA13-03, QA13-16, QA13-05)

intent: [intent.md](intent.md) · previous: 2026-11-08-ios-start-library, 2026-11-16-user-agreement-two-checks
depends: none
roadmap: none
linear: SEO-100
screens: none (시안 없음. 보고서 캔버스 https://claude.ai/artifact/HsFJ2rDEkojs3H9jvq2iwu 보드 `Blockers`(QA13-03), `Medium`(QA13-05), `Low`(QA13-16), 캔버스 버전 1794828194-38d5)

## Design

서버·API는 바꾸지 않는다. 이미 나간 앱은 없고, 서버 계약이 그대로라 깨질 것도 없다.

### 시작 요청 제한 시간 (IOS-17, AUTH-02)

```
start()
  1. /app-config ── 5초 안에 답 ── 그대로(지금과 같음)
                └─ 5초 지남 → 요청 취소, 연결 실패와 같은 길: 기기에 둔 설정 → 없으면 .launchFailed
  2. 최소 버전, 토큰 확인(지금과 같음)
  3. GET /me ──── 5초 안에 답 ── 그대로
                └─ 5초 지남 → 요청 취소, APIError.network와 같은 길:
                               둔 동의 버전 == 지금 → .main(오프라인), 아니면 .launchFailed
```

- 두 요청을 지금처럼 차례로 부른다. 각 요청을 5초 타이머와 경주시키고(`withThrowingTaskGroup`), 먼저 끝난 쪽을 쓰고 남은 쪽은 취소한다. 그래서 합쳐 10초를 넘지 않는다.
- 제한 시간에 걸리면 `APIError.network`를 던진다. `/app-config`는 지금 모든 실패를 기기에 둔 값으로 받고(`2026-11-08-ios-start-library` report launch-gate), `routeSignedIn`은 `APIError.network`를 오프라인 길로 받는다. 새 분기는 없다.
- 도우미는 앱 타깃 `App/LaunchTimeout.swift` 하나. `AppModel`이 `start()`와 `routeSignedIn` 안의 두 부르기에만 쓴다. `APIClient` 패키지와 `URLSessionTransport()`(기본 60초)는 그대로다.
- 시계는 `AppModel.init`에 `launchClock: any Clock<Duration> = ContinuousClock()`로 받는다(`ActionListModel`의 `clock`과 같은 방식). 테스트는 손으로 돌리는 시계를 넣는다.
- 로그인 버튼 뒤의 `/me`(`signIn()` → `routeSignedIn`)도 같은 도우미를 지난다. 같은 함수라 따로 나누지 않는다.

### 실패 화면 문구 (IOS-17)

`LaunchFailedView`: 제목 "연결하지 못했어요", 그림 `wifi.slash` 그대로, 본문 "잠시 뒤에 다시 해 주세요", 버튼 "다시 해 보기"(`dsPrimary`) 그대로.

### 시작 확인 중 화면 (IOS-29)

- `RootView`의 `.launching`은 `ProgressView()` 대신 `Features/Launch/LaunchingView`를 그린다.
- `LaunchingView`: 바탕 `Color("LaunchBackground")`가 안전 영역을 넘어 화면 전체, 가운데 `Image("LaunchLogo")`, 그 아래 작은 `ProgressView()`. 그림은 시작 화면(`Info.plist` `UILaunchScreen`)과 같은 자리(화면 가운데)에 둔다. 스피너는 그림을 밀어 올리지 않게 겹쳐 놓는다(`overlay`·`offset`처럼 자리를 차지하지 않는 방식).
- 다크 모드는 `LaunchBackground` 색 자산의 어두운 값을 그대로 쓴다.

### 동의 화면 "취소" (AUTH-04)

- `AgreementView`를 `NavigationStack`으로 감싸고 `ToolbarItem(placement: .cancellationAction)`에 `Button("취소")`. 내비게이션 제목은 두지 않는다(본문 "시작하기 전에" 그대로). 위 여백 96은 막대 높이만큼 줄인다.
- `AgreementModel.cancel()` → `appModel.logout()`.
  - `.done` → `AppModel`이 `.signIn`으로 바꾼다(지금 로그아웃과 같음: 기기 해제, 원격 알림 해제, `POST /auth/logout`, 사진 폴더 정리, 서명 데이터 지우기).
  - `.blocked(count)` → `.agreement`에 남고 알림 "올리는 중인 사진이 있어요" / "사진 N장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요" / "확인". 설정(`SettingsView`)의 알림과 같은 말이다.
  - `.ignored` → 아무것도 하지 않는다.
- `canCancel = !isSubmitting && !isCancelling`. "시작하기"를 보내는 동안 "취소"는 꺼지고, 취소가 도는 동안 "시작하기"도 꺼진다.

## Decisions

- 두 요청은 차례로, 각 5초(합 10초 이하). 버린 것: 동시에 보내고 각 10초(머지된 IOS-17 V1·V3 "GET /me 0번"과 부딪히고 필요 없는 `/me`를 보냄), 차례로 각 10초(최대 20초) (사람, intent Q1)
- 제한 시간 5초는 `LaunchTimeout.swift`의 상수 한 곳에 둔다. 정책 숫자는 `/app-config`로 받는다는 규칙(루트 `CLAUDE.md`)의 예외다. 이 값은 `/app-config`를 받기 전에 써야 한다. 버린 것: Info.plist 빌드 설정(바꿀 일이 없고 키만 늘어남), `/app-config`로 받기(그 요청 자체에는 못 씀) (위험: 정책 숫자 규칙 예외)
- "시작하기"를 보내는 동안 "취소"를 끈다. 버린 것: 둘 다 허용하고 `enter()`의 토큰 확인에 맡기기(동의는 서버에 남았는데 앱은 로그아웃되는 엇갈림) (위험: 동시성)
- 제한 시간에 걸린 요청은 취소한다. 늦게 온 답이 상태를 덮지 않고, 매달린 요청이 남지 않는다 (위험: 자원소모, 묻지 않음)
- 제한 시간을 지나 기기 값으로 가는 길은 지금 연결 실패 길과 같아 최소 버전·동의 확인을 건너뛰지 않는다(`2026-11-08-ios-start-library` spec Decisions "건너뛰는 길이 없다"대로) (위험: 인증, 묻지 않음)
- 취소는 새 정리 코드를 만들지 않고 `AppModel.logout()`을 그대로 부른다. 안 올라간 사진 막기도 그 함수 하나에 있다(SET-04, `ios/CLAUDE.md` "앱이 책임지는 것") (위험: 작업유실, 묻지 않음)
- 실패 화면 문구는 서버가 멈춘 경우와 인터넷이 끊긴 경우를 가리지 않는 말로 쓴다. 본문은 서재 `v2-LoadError`의 "잠시 뒤에 다시 해 주세요"와 같다 (사람, intent Q2)
- 첫 가입 뒤 동의 화면에서 취소하면 빈 계정이 남는다. 지금 앱을 끄는 것과 같아 이 폴더에서 지우지 않는다 (결정 노트 QA13-05)
- 로그인 버튼 뒤 `/me`도 같은 제한 시간을 지난다. 같은 `routeSignedIn`이라 나누면 코드만 늘어난다
- Dependencies: none

<!-- 읽음: docs/work/2026-11-08-ios-start-library/ intent·spec·report (시작 분기, V1·V3·V16, launch-gate Assumptions) -->
<!-- 읽음: docs/work/2026-11-16-user-agreement-two-checks/ intent·spec (동의 화면 최근 동작, AUTH-04 V17 소스 검사) -->
<!-- 읽음: ios/ChaekmeokjaTests/AgreementTwoChecksSourceTests.swift, QA12SourceTests.swift ("취소"를 더해도 문구 수가 그대로인지) -->
<!-- 읽음: ios/Chaekmeokja/Features/Settings/SettingsModel.swift (logoutBlockedMessage 문구) -->

## Verify

- V1 (IOS-17) `/app-config`가 답하지 않음(취소될 때까지 기다리는 가짜), 둔 설정 없음 → 시계 5초 뒤 `.launchFailed`, `GET /me` 0번 / 4.9초에는 `.launching`. 대조군: 4초 뒤 200 → `.signIn`(토큰 없음)
- V2 (IOS-17) `/app-config`가 답하지 않음, 둔 설정 있음(최소 버전이 앱보다 낮음), 토큰 있음 → 5초 뒤 `GET /me` 1번 부름, 그 답(200, 두 버전 같음)으로 `.main` / 둔 설정의 최소 버전이 앱보다 높음 → 5초 뒤 `.updateRequired`, `GET /me` 0번
- V3 (AUTH-02) `/app-config` 200, `GET /me`가 답하지 않음, 둔 동의 버전이 지금과 같음 → 5초 뒤 `.main`, `userID`는 둔 값 / 둔 값이 옛 버전 → `.launchFailed` / 둔 값 없음 → `.launchFailed`. 대조군: `GET /me` 4초 뒤 200 → `.main`, `userID`는 받은 id
- V4 (IOS-17) 두 요청 모두 답하지 않음, 둔 설정과 같은 동의 버전 있음 → 시계 10초 뒤 `.main` / 9.9초에는 `.launching`
- V5 (IOS-17) 제한 시간에 걸린 `/app-config`와 `GET /me` 가짜가 각각 취소를 받는다(취소 받은 수 1). 대조군: 4초에 답한 요청은 취소를 받지 않는다(0)
- V6 (IOS-17) 제한 시간 뒤 "다시 해 보기"(`start()`)에 `/app-config` 200 → 다음 단계로 감, `/app-config` 합 2번
- V7 (IOS-17) 제한 시간은 시작 요청에만: 소스에서 `LaunchTimeout`(도우미 이름)이 `App/AppModel.swift`와 `App/LaunchTimeout.swift` 밖에 0번 / `APIService.live`는 `URLSessionTransport()`를 그대로 쓴다 (지금도 맞음: 패키지를 고치지 않는다)
- V8 (IOS-17) 업데이트 필요 → `GET /me` 0번, 설정 없음 실패 → `GET /me` 0번 (지금도 맞음: 머지된 IOS-17 V1·V3가 그대로 통과)
- V9 (IOS-17) `LaunchFailedView.swift` 소스: "연결하지 못했어요", "잠시 뒤에 다시 해 주세요", "다시 해 보기" 각 1번, "인터넷에 연결되어 있지 않아요" 0번
- V10 (IOS-29) `RootView.swift`의 `.launching`이 `LaunchingView`를 그림(소스에 `LaunchingView(` 1번), `ProgressView()` 0번 / `LaunchingView.swift`에 `"LaunchBackground"`, `"LaunchLogo"`, `ProgressView(` 각 1번, `ignoresSafeArea` 1번 이상, `overlay(` 또는 `offset(` 1번 이상, `ProgressView(`가 `Image("LaunchLogo")`와 같은 `VStack`·`HStack` 안에 없음(그림 자리를 밀지 않음). 대조군: `Config/Info.plist` `UILaunchScreen`의 색 이름 `LaunchBackground`, 그림 이름 `LaunchLogo` (지금도 맞음)
- V11 (AUTH-04) 동의 화면에서 `cancel()`, 안 올라간 사진 0장 → `logout()` 1번: `POST /auth/logout` 1번, 토큰 지워짐, `.signIn`. 대조군: `cancel()`을 부르지 않음 → `.agreement`, `POST /auth/logout` 0번
- V12 (AUTH-04) 안 올라간 사진 2장, `cancel()` → `.agreement` 그대로, `POST /auth/logout` 0번, 토큰 남음, 알림 상태(막힌 수 2)와 문구 "사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요" / 알림 닫기 → 막힌 수 nil. 대조군: 사진이 다 올라간 뒤 `cancel()` → `.signIn`
- V13 (AUTH-04) "시작하기"를 보내는 중(`POST /me/agreements`가 아직 답하지 않음) → `canCancel` false, `cancel()`을 불러도 `POST /auth/logout` 0번 / 답(200) 뒤 → `.main` / 422로 끝난 뒤 → `canCancel` true. 대조군: 보내지 않은 처음 → `canCancel` true (위험: 동시성)
- V14 (AUTH-04) 취소가 도는 중(`POST /auth/logout`이 아직 답하지 않음) → `canStart` false, 시작하기를 불러도 `POST /me/agreements` 0번 / 그사이 `cancel()`을 한 번 더 → `POST /auth/logout` 합 1번(두 번째는 `.ignored`), 알림 상태 nil, 상태 `.agreement` 그대로
- V15 (AUTH-04) `AgreementView.swift` 소스(주석 줄 뺌): `Button("취소")` 1번, `.cancellationAction` 1번, `NavigationStack` 1번, 알림 제목 "올리는 중인 사진이 있어요" 1번. 대조군: AUTH-04 V17이 세는 문구 수 그대로 (지금도 맞음: 문구를 바꾸지 않는다)
- V16 (AUTH-02) 로그인 버튼(`signIn()`, 가짜 Apple 창·`POST /auth/apple/login` 성공) 뒤 `GET /me`가 답하지 않음, 둔 동의 버전이 지금과 같음 → 시계 5초 뒤 `.main` / 4.9초에는 `.signIn` 그대로 / 둔 값 없음 → 5초 뒤 `.launchFailed`

## Deferred

- 실기기 비행기 모드와 느린 망(Network Link Conditioner)에서 5초가 짧지 않은지 확인. 시뮬레이터에서 서버를 끈 흉내로만 본다. 짧으면 값만 바꾼다
- 시작 화면과 `LaunchingView`의 그림 자리가 픽셀까지 맞는지는 스크린샷으로 확인한다. 테스트는 소스와 이름만 본다
- 첫 가입 뒤 취소로 남는 빈 계정 정리(지금과 같음)
