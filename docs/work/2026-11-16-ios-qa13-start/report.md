# Report: 앱 시작 길 고치기 (QA13-03, QA13-16, QA13-05)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 제한 시간에 걸린 요청은 취소해 늦은 답이 상태를 덮지 않게 함 (spec Decisions, 위험: 자원소모, 묻지 않음)
- design: 제한 시간 뒤 기기 값으로 가는 길이 최소 버전·동의 확인을 건너뛰지 않음 (spec Decisions, 위험: 인증, 묻지 않음)
- design: 동의 화면 취소는 `AppModel.logout()`을 그대로 불러 안 올라간 사진을 막음 (spec Decisions, 위험: 작업유실, 묻지 않음)

## Assumptions

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 제한 시간 취소가 `/me`의 토큰 갱신을 끊음 | Medium | kept | `TokenRefresher`가 구조 없는 `Task`로 갱신해 취소가 닿지 않음. 결과가 같음 | launch-timeout |
| 취소에 반응하지 않는 작업이면 5초 제한이 풀림 | Medium | kept | 지나는 것은 `URLSession` 요청 둘뿐이고 취소에 반응함. 결과가 같음 | launch-timeout |
| V7이 `AppModel` 안 부르기 수를 세지 않음 | Low | kept | 리뷰가 남긴 것. 소스 검사 강화는 다음 일 | launch-timeout |
| `start()` 자체가 취소되면 시간 초과와 같게 다룸 | Low | kept | 제한 시간 전에도 같은 동작 | launch-timeout |

## Not tested
- launch-timeout: 취소에 반응하지 않는 작업 앞에서 제한 시간이 지켜지는지
- launch-timeout: 실제 `ContinuousClock`·`URLSession`으로 5초에 끊기는지(기본 시계 값 포함)
- launch-timeout: 제한 시간 도중 로그아웃되는 경우(`enter()`의 토큰 확인)
- launch-timeout: V7·V8은 spec에 "(지금도 맞음)"이 붙은 줄. 구현 전 실패는 컴파일 실패로만 봄(V7 대조군 줄이 `AppModel.swift`의 `LaunchTimeout`을 셈)
