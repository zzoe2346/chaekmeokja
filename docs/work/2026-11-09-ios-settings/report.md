# Report: 설정 화면과 로그아웃·계정 삭제

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: `AuthEvent.loggedOut`에도 원격 알림을 해제한다 (spec Decisions, 위험: 데이터노출, 묻지 않음)
- design: 설정 바꾸기 요청을 차례로 하나씩 보낸다 (spec Decisions, 위험: 동시성, 묻지 않음)
- design: 삭제 사유 글을 로그·이벤트·오류 설명에 남기지 않는다 (spec Decisions, 위험: 데이터노출, 묻지 않음)
- slice: 캔버스 버전이 spec의 1794114384-b0db가 아니라 1794233538-7783이다. 다섯 보드 문구는 spec과 같다

## Assumptions
- slice: 새 API는 기존 `MeAPI`·`DevicesAPI`·`AuthAPI`에 요구를 더하지 않고 `SettingsAPI`·`DeviceUnregisterAPI`·`AccountDeleteAPI` 새 프로토콜로 둔다 (머지된 테스트 가짜가 기존 프로토콜을 따라 컴파일이 깨짐)
- slice: "`deviceId` 없음"을 읽으려고 `DeviceIdentity.savedDeviceId`(만들지 않고 읽기)를 더한다 (지금 `deviceId`는 읽으면 만든다) (위험: 데이터노출)
- slice: 시간 고르기는 보드처럼 시간 줄 아래에 펼치는 휠이고, "닫음"은 펼침을 접거나 화면을 떠나는 것 (보드 `v2-TimePicker`)
- slice: V20b는 머지된 코드(AUTH-02 V15)가 이미 만족해 구현 전에도 통과할 것으로 본다 (단위 5에서 Not tested에 적는다)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
