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

- 1: `GET /me`의 `reviewTime`이 null이면 "21:00"으로, `providers`·`settings`가 빠지면 빈 목록·기본 설정으로 읽는다 (openapi는 필수 칸이라 옛 서버 대비만. PATCH는 바꾼 칸만 보내 기본값이 저절로 나가지 않는다)
- 1: 문의 주소 자리 값 `SUPPORT_URL = https://chaekmeokja.app/support` (spec Deferred, `TERMS_URL`과 같은 방식)

## Changes
- 1: DEBUG "컴포넌트 보기" 버튼을 서재 툴바 왼쪽으로 옮겼다 (오른쪽은 설정 버튼)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| `GET /me` 칸 누락을 기본값이 감춘다 | Medium | kept | 서버가 필수로 보내는 칸이고, 화면만 틀리며 PATCH는 바꾼 칸만 보낸다 | 단위 1 |
| V1이 경로와 `GET /me`를 두 조각으로 확인 | Medium | kept | 화면 연결은 뷰 몫이라 모델 테스트로 둔다. App-only | 단위 1 |
| 토글이 `.constant`, 시간 줄 누르기 막기 없음 | Low | kept | 단위 2~4가 채운다 | 단위 1 |
| 불러온 뒤 다시 실패하면 앞 값을 둔다 | Low | kept | spec이 다루지 않음. 낡은 값 표시는 다음에 | 단위 1 |
| `SupportURL` 자리 값 | Low | kept | spec Deferred | 단위 1 |

## Not tested
- 1: 서재 툴바 설정 버튼 모양, `AppRouteDestination` → `SettingsView` 연결과 탭 바 숨김, 뼈대·실패 화면, 이메일 줄 숨김, 도움말 줄과 메서드 연결 (모델만 확인)
- 1: V4는 `Bundle.main` 값과 맞대므로 주소가 실제 페이지인지는 보지 않는다
