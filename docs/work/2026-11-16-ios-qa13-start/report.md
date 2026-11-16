# Report: 앱 시작 길 고치기 (QA13-03, QA13-16, QA13-05)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 제한 시간에 걸린 요청은 취소해 늦은 답이 상태를 덮지 않게 함 (spec Decisions, 위험: 자원소모, 묻지 않음)
- design: 제한 시간 뒤 기기 값으로 가는 길이 최소 버전·동의 확인을 건너뛰지 않음 (spec Decisions, 위험: 인증, 묻지 않음)
- design: 동의 화면 취소는 `AppModel.logout()`을 그대로 불러 안 올라간 사진을 막음 (spec Decisions, 위험: 작업유실, 묻지 않음)

## Assumptions

- agreement-cancel: 막힘 알림 상태와 문구 이름을 설정 화면과 같게 둠(`logoutBlockedCount`, `logoutBlockedMessage`, `dismissLogoutBlocked()`) (spec이 "설정의 알림과 같은 말"이라 함)
## Changes

- launch-screens: V10 대조군이 전처리 줄(`#if`)이 든 `ios/Config/Info.plist`를 그대로 파싱해 실패했다. 준비 고침 커밋으로 `#` 줄을 빼고 읽게 했다(판정 줄 그대로)
## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 제한 시간 취소가 `/me`의 토큰 갱신을 끊음 | Medium | kept | `TokenRefresher`가 구조 없는 `Task`로 갱신해 취소가 닿지 않음. 결과가 같음 | launch-timeout |
| 취소에 반응하지 않는 작업이면 5초 제한이 풀림 | Medium | kept | 지나는 것은 `URLSession` 요청 둘뿐이고 취소에 반응함. 결과가 같음 | launch-timeout |
| 실패 화면 아이콘 `wifi.slash`가 서버 오류에도 인터넷 끊김을 가리킴 | Low | kept | spec이 아이콘을 그대로 두라고 정함 | launch-screens |
| `LaunchingView` 스피너 48pt 아래 자리와 그림 크기 | Low | kept | 스크린샷 확인 몫(spec Deferred) | launch-screens |
| 두 번째 취소가 `logout()`의 `.ignored`가 아니라 `canCancel`에서 먼저 막힘 | Low | kept | 결과(서버 호출 1번)가 spec V14와 같음 | agreement-cancel |
| 동의 화면 위 여백 96 → 52를 보는 테스트 없음 | Low | kept | spec Verify에 없음. 스크린샷 몫 | agreement-cancel |
| V7이 `AppModel` 안 부르기 수를 세지 않음 | Low | kept | 리뷰가 남긴 것. 소스 검사 강화는 다음 일 | launch-timeout |
| `start()` 자체가 취소되면 시간 초과와 같게 다룸 | Low | kept | 제한 시간 전에도 같은 동작 | launch-timeout |

## Not tested
- launch-timeout: 취소에 반응하지 않는 작업 앞에서 제한 시간이 지켜지는지
- launch-timeout: 실제 `ContinuousClock`·`URLSession`으로 5초에 끊기는지(기본 시계 값 포함)
- launch-timeout: 제한 시간 도중 로그아웃되는 경우(`enter()`의 토큰 확인)
- launch-timeout: V7·V8은 spec에 "(지금도 맞음)"이 붙은 줄. 구현 전 실패는 컴파일 실패로만 봄(V7 대조군 줄이 `AppModel.swift`의 `LaunchTimeout`을 셈)
- launch-screens: 스피너·그림의 실제 위치와 시작 화면과의 깜빡임, 다크 모드 바탕 값(스크린샷 몫)
- launch-screens: `.launchFailed`에서 `LaunchFailedView`가 뜨고 재시도가 `onRetry`를 부르는지(이 단위 테스트는 소스만 봄)
- agreement-cancel: 화면의 "취소"가 실제로 `cancel()`을 부르는지, `.disabled(!canCancel)`와 알림 `Binding` 연결(소스 문자열 수와 모델만 봄)
- agreement-cancel: `NavigationStack` 안 레이아웃과 위 여백(스크린샷 몫)
