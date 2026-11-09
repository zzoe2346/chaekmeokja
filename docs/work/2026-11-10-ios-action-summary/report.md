# Report: 해보기 제안과 독서 완료 요약 화면

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: finish `Idempotency-Key`는 본문마다 하나, 화면 모델에만 둠 (spec Decisions, 위험: 중복)
- design: 409 `SUGGESTION_IN_PROGRESS`에 저절로 다시 부르지 않음 (spec Decisions, 위험: 동시성)
- design: 외 3개는 spec Decisions

## Assumptions

- slice: V20b(다시 연 S10의 남은 횟수 글)를 단위 2가 아니라 다시 제안 단위 4에 둠 (남은 횟수 글이 단위 4에서 처음 생김)
- slice: V26b를 알림 묻기 단위 6에 둠 (판정 끝이 `GET /me` 1번이라 단위 5만으로는 통과할 수 없음)
- slice: V21(첫 제안 503과 넘기기)을 불러오기 단위 2에 둠 (503 화면과 finish 없는 넘기기가 불러오기 응답에서 처음 나옴)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 계약: `PATCH /me/settings` 본문에 `notificationAsked` | Low | kept | 값이 있을 때만 보내 기존 본문은 그대로, 서버는 이미 받음(V37) | settings-share |
| 동작 변경: 권한 판단과 분 단위 계산을 꺼냄 | Low | kept | 분기와 계산이 옮기기 전과 같음. `ReviewTimeStep` 직접 테스트는 없고 V34가 단위 6에서 봄 | settings-share |
| 자원소모: 응답 전 "다시 해 보기" 두 번 | Medium | kept | 요청 중 가드가 막음. Verify에 없는 시나리오라 테스트를 지어 넣지 않음 | action-load |
| 화면이 다시 나타나면 제안을 다시 불러 고른 것을 잃음 | Medium | fixed | `onAppear`를 한 번만 부르게 함 | action-load |
| `ACTION_UNAVAILABLE`이 아닌 503도 만들지 못함 화면 | Medium | fixed | 그 코드만 만들지 못함 화면, 다른 503은 불러오지 못함 화면 | action-load |
| 카드 순서를 서버 응답 순서에 기댐 | Medium | kept | 응답에 `slot`이 없고 서버가 slot 순으로 줌(action-suggest spec) | action-load |
| 새 API 디코딩의 APIClient 테스트 없음 | Low | kept | Verify가 화면 모델 층만 봄 | action-load |

## Not tested

- action-load: 응답 전 "다시 해 보기" 두 번은 테스트 없음(가드를 지워도 통과)
- action-load: 뷰와 `SessionFlowView`의 `.action` 연결은 테스트 없음
- action-load: 새 API의 JSON 디코딩(`sources` 없음, `text` null)은 테스트 없음

- settings-share: `ReviewTimeWheel`이 S17에서 `pickTime`으로 이어지는지는 머지된 `SettingsTimePickerTests`에 기댐
- settings-share: `requestAuthorization`이 던질 때 `NotificationPermission.granted`가 false인지는 테스트 없음
