# Report: 설정 화면과 로그아웃·계정 삭제

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: `AuthEvent.loggedOut`에도 원격 알림을 해제한다 (spec Decisions, 위험: 데이터노출, 묻지 않음)
- design: 설정 바꾸기 요청을 차례로 하나씩 보낸다 (spec Decisions, 위험: 동시성, 묻지 않음)
- design: 삭제 사유 글을 로그·이벤트·오류 설명에 남기지 않는다 (spec Decisions, 위험: 데이터노출, 묻지 않음)
- build: 머지된 MY-02 V12(`MySentencesFilterTests`)가 전체 실행에서 두 번 흔들렸다(따로 돌리면 통과). 이 폴더는 고치지 않았다
- slice: 캔버스 버전이 spec의 1794114384-b0db가 아니라 1794233538-7783이다. 다섯 보드 문구는 spec과 같다
- build: `DELETE /me`의 `APIError.loggedOut`을 spec대로 지운 것으로 보고 안 올라간 사진까지 지운다. 앱은 "이미 지운 계정"과 "리프레시 토큰이 폐기된 계정"을 가르지 못해, 세션이 끊긴 채 삭제를 누르면 계정은 남고 사진만 지워질 수 있다. 바꾸려면 spec 5절·V28을 고쳐야 한다

## Assumptions
- slice: 새 API는 기존 `MeAPI`·`DevicesAPI`·`AuthAPI`에 요구를 더하지 않고 `SettingsAPI`·`DeviceUnregisterAPI`·`AccountDeleteAPI` 새 프로토콜로 둔다 (머지된 테스트 가짜가 기존 프로토콜을 따라 컴파일이 깨짐)
- slice: "`deviceId` 없음"을 읽으려고 `DeviceIdentity.savedDeviceId`(만들지 않고 읽기)를 더한다 (지금 `deviceId`는 읽으면 만든다) (위험: 데이터노출)
- slice: 시간 고르기는 보드처럼 시간 줄 아래에 펼치는 휠이고, "닫음"은 펼침을 접거나 화면을 떠나는 것 (보드 `v2-TimePicker`)
- slice: V20b는 머지된 코드(AUTH-02 V15)가 이미 만족해 구현 전에도 통과할 것으로 본다 (단위 5에서 Not tested에 적는다)

- 1: `GET /me`의 `reviewTime`이 null이면 "21:00"으로, `providers`·`settings`가 빠지면 빈 목록·기본 설정으로 읽는다 (openapi는 필수 칸이라 옛 서버 대비만. PATCH는 바꾼 칸만 보내 기본값이 저절로 나가지 않는다)
- 1: 문의 주소 자리 값 `SUPPORT_URL = https://chaekmeokja.app/support` (spec Deferred, `TERMS_URL`과 같은 방식)

- 2: 설정 바꾸기 실패 띠는 4초 뒤나 누르면 사라진다 (spec에 띠 시간이 없다)
- 3: ④ 등록은 `PushRegistrar.registerAfterPermission()`(권한을 다시 읽지 않는 원격 등록)을 더해 부른다. ④에 권한을 받은 뒤 부를 이름이 없었다
- 3: V8b "등록 가짜가 실패"는 등록 뒤 기기 PUT이 실패하는 상황으로 읽었다. 모델은 등록 결과를 받지 않는다
- 4: `reviewTimeStepMinutes`가 없으면(옛 캐시) 1분 단위로 고르게 하고 서버 422를 띠로 보인다 (코드에 30을 두지 않는다)
- 4: "바뀐 경우에만"은 휠에서 고른 적이 있고 서버 값과 다를 때로 읽었다. 단위에 맞춰 보인 값만으로는 보내지 않는다
- 4: 휠은 보드처럼 시간 줄 아래에 펴고, 줄을 다시 누르거나 화면을 떠나면 닫는다
- 6: `AccountDeleteModel`은 만들 때의 업로드 큐를 잡아 두고 삭제 뒤 그 큐를 비운다. 실제 앱에서 `DELETE /me`의 갱신 실패가 `AuthEvent.loggedOut`을 먼저 내 큐를 내려도 지운 계정의 사진을 남기지 않으려고 (작업유실·데이터노출)
- 6: 확인은 알림(`alert`)으로 띄운다. 도는 동안 사유 화면 전체를 끄고 뒤로 가기를 숨긴다
- 6: `deletionReasonMaxLength`가 없으면(옛 캐시) 글을 막지 않고 카운터를 숨긴 채 서버 422를 띠로 보인다
- 6: "기타" 글은 다른 사유로 바꿔도 화면에 남기지만 보내지 않는다
- 5: 로그아웃 결과에 `.ignored`(이미 도는 중)를 더했다. 설정 화면은 이때 아무것도 띄우지 않는다
- 5: 로그아웃이 서버를 기다리는 동안 새 사진이 들어왔으면 올라간 사진만 지우고 남긴다 (작업유실)

## Changes
- 2: V8을 단위 3으로 옮겼다. "등록·해제 0번"을 확인할 이름(권한·등록 자리)이 단위 3에서 생긴다
- 2: 리뷰가 V11·V11b의 최종 값 판정이 약하다고 해 `SettingsChangeOrderTests`를 더했다(줄 중간 화면 값, 마지막 응답이 다른 값)
- 6: 리뷰가 V28이 실제 이벤트 순서(갱신 실패 이벤트가 먼저 큐를 내림)를 보지 않는다고 해 `AccountDeleteEventOrderTests`를 더했다
- 1: DEBUG "컴포넌트 보기" 버튼을 서재 툴바 왼쪽으로 옮겼다 (오른쪽은 설정 버튼)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| `GET /me` 칸 누락을 기본값이 감춘다 | Medium | kept | 서버가 필수로 보내는 칸이고, 화면만 틀리며 PATCH는 바꾼 칸만 보낸다 | 단위 1 |
| V1이 경로와 `GET /me`를 두 조각으로 확인 | Medium | kept | 화면 연결은 뷰 몫이라 모델 테스트로 둔다. App-only | 단위 1 |
| 토글이 `.constant`, 시간 줄 누르기 막기 없음 | Low | kept | 단위 2~4가 채운다 | 단위 1 |
| 불러온 뒤 다시 실패하면 앞 값을 둔다 | Low | kept | spec이 다루지 않음. 낡은 값 표시는 다음에 | 단위 1 |
| `SupportURL` 자리 값 | Low | kept | spec Deferred | 단위 1 |
| V11·V11b가 마지막 응답·줄 중간 값을 확인하지 못함 | Medium | fixed | `SettingsChangeOrderTests` 더함 | 단위 2 |
| 화면을 닫으면 줄에 선 변경이 버려짐(`[weak self]`) | Low | fixed | 줄의 Task가 모델을 붙잡는다 | 단위 2 |
| 켜기가 단위 3 전까지 권한 없이 PATCH | Low | kept | 같은 스택에서 단위 3이 바꾼다 | 단위 2 |
| 끌 때 권한 띠가 남음 | Medium | fixed | 끄면 띠를 지운다 | 단위 3 |
| 권한을 묻는 동안 끄면 켜기 PATCH가 뒤에 나감 | Medium | fixed | 묻기 뒤 토글이 꺼져 있으면 멈춘다 | 단위 3 |
| V8b가 등록 실패를 흉내 내지 못함 | Medium | kept | 등록은 결과가 없는 부르기라 모델이 실패를 알 길이 없다 | 단위 3 |
| `registerAfterPermission()` 실제 연결 테스트 없음 | Medium | kept | 시스템 등록이라 App-only | 단위 3 |
| V6이 등록·PATCH 순서, V8이 해제 0번을 확인하지 않음 | Low | kept | 해제는 단위 5에서 생긴다 | 단위 3 |
| 묻기가 throw하면 거절로 본다 | Low | kept | 띠로 같은 안내를 한다 | 단위 3 |
| 휠이 연 값과만 비교해 일부러 고른 값을 안 보냄 | Medium | fixed | 고른 적이 있고 서버 값과 다르면 보낸다 | 단위 4 |
| 휠이 열린 채 알림을 끄면 꺼진 알림의 시간이 저장됨 | Medium | fixed | 끄면 휠을 저장 없이 접는다 | 단위 4 |
| 시간 PATCH 실패 되돌림 테스트 없음 | Medium | kept | 같은 `send` 줄이 V10처럼 되돌린다 | 단위 4 |
| 단위를 모델을 만들 때 한 번만 받음 | Low | kept | 화면을 열 때마다 새로 만든다 | 단위 4 |
| 60의 약수가 아닌 단위 | Low | kept | 서버가 정한다 | 단위 4 |
| 로그아웃이 서버를 기다리는 동안 들어온 사진을 지움 | Medium | fixed | 지우기 전에 다시 세어 남은 것이 있으면 올라간 것만 지운다 | 단위 5 |
| 기기 해제 실패 시 서버 행이 남고 원격 해제만으로 토큰 무효가 확정되지 않음 | Medium | kept | spec Decisions·Deferred가 받아들였다. 서버 정리는 reminder 쪽 | 단위 5 |
| 로그아웃 중 `.loggedOut` 이벤트가 겹침 | Medium | kept | 해제가 두 번 불려도 결과가 같고 `removeAll`이 마지막에 정리 | 단위 5 |
| 기기 해제에 시간 초과가 따로 없음 | Low | kept | URLSession 기본값. 진행 표시는 다음에 | 단위 5 |
| 시트·알림 제목 문구 테스트 없음 | Low | kept | View 몫, App-only | 단위 5 |
| 같은 문구 띠의 타이머가 다시 시작하지 않음 | Low | kept | 값이 틀리지 않고 일찍 사라질 뿐 | 단위 2 |
| 실제 422 매핑 패키지 테스트 없음 | Low | kept | 공통 `sendJSON` 오류 매핑을 쓴다 | 단위 2 |
| `loggedOut`을 삭제로 보아 세션만 끊긴 계정의 사진을 지움 | Medium | kept | spec 5절·Decisions·V28이 정했다. Read first에 적었다 | 단위 6 |
| 이벤트가 먼저 큐를 내리는 실제 순서를 테스트가 보지 않음 | Medium | fixed | `AccountDeleteEventOrderTests` 더함 | 단위 6 |
| `removeAll` 때 도는 업로드 단계가 지운 계정으로 이어 감 | Medium | kept | 로그아웃과 같은 큐 한계. 큐는 멈추고 폴더는 지운다 | 단위 6 |
| 가장자리 밀기로 삭제 중 화면을 떠남 | Medium | fixed | 효과 없는 `interactiveDismissDisabled`를 빼고 뒤로 가기 숨김(밀기도 꺼짐)만 둔다 | 단위 6 |
| V30이 고정 오류 값만 봐 실제 오류 경로의 새는 것을 못 잡음 | Medium | kept | 패키지 V30이 실제 `APIService` 오류 설명을 본다 | 단위 6 |
| 큐를 모델을 만들 때 한 번 잡음 | Low | kept | 설정은 `.main`에서만 열려 큐가 이미 있다 | 단위 6 |
| 카운터가 앞뒤 공백까지 셈 | Low | kept | 입력 칸 글자 수를 보인다. 보낼 때 지운다 | 단위 6 |
| `handle(.loggedOut)`과 정리가 두 번 돔, `logout()`과 겹침 | Low | kept | 같은 정리로 끝나고 삭제 중 화면을 끈다 | 단위 6 |
| 422 띠가 서버 문구를 그대로 보임 | Low | kept | 서버가 사유 글을 되돌리지 않는다 | 단위 6 |

## Not tested
- 6: 사유 화면·확인 알림·띠·가장자리 밀기(View), "기타" 칸 연결, `deletionReasonMaxLength` nil, 정리 중 `removeAll` 실패, 도는 업로드 단계와 삭제 겹침
- 1: 서재 툴바 설정 버튼 모양, `AppRouteDestination` → `SettingsView` 연결과 탭 바 숨김, 뼈대·실패 화면, 이메일 줄 숨김, 도움말 줄과 메서드 연결 (모델만 확인)
- 5: V20b는 머지된 코드(AUTH-02 V15)가 이미 만족해 구현 전에도 통과했을 수 있다(`.loggedOut` → `.signIn`, 서재 캐시 지움)
- 5: 확인 시트·막힘 알림 Binding, `confirmLogout` 두 번 겹침, 실제 `APIService`의 401과 DELETE, 로그아웃 중 새 사진
- 4: 휠 세 칸 → `pickTime` 연결, 줄 누르기·`onDisappear` 닫기, `AppModel`의 단위 넘기기, 단위 nil → 1분, 단위에 맞는 값이 그대로 열림, 시간 PATCH 실패 되돌림
- 3: 띠가 켜진 채 끄기, provisional·ephemeral, 등록·PATCH 순서, View 띠와 "설정 열기", scenePhase 연결, 묻는 동안 앞으로 옴, 허락 뒤 PATCH 실패
- 2: 끄기 본문의 `timeZone` 없음(V8, 단위 3), `reviewEnabled` 줄 세우기, 첫 성공·둘째 실패 되돌림, 줄 중 `load()` 겹침, 토글 바인딩
- 1: V4는 `Bundle.main` 값과 맞대므로 주소가 실제 페이지인지는 보지 않는다
