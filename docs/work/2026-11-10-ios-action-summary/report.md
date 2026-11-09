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

- action-regenerate: spec에 없는 방어로, 다시 제안 응답이 `finished`면 요약으로 가고 응답에서 빠진 고른 카드는 잃지 않게 앞에 둠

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
| 중복: 응답 없던 finish 뒤 고름을 바꿔 새 키로 다시 저장 | Medium | kept | 서버가 마친 세션의 finish에 저장된 결과로 201을 줌(spec Decisions) | action-finish |
| `actionContentMaxLength`를 모를 때 길이 초과 422가 다시 불러오기로 감 | Medium | kept | 옛 캐시에서만 생김. 앱이 길이를 알면 자름 | action-finish |
| V38이 화면 모델의 누설을 거의 확인하지 못함 | Medium | kept | 모델에 로그 호출이 없고 띠는 고정 문구. 앱 로그와 오류 값은 확인함 | action-finish |
| 저장 성공 뒤 화면이 바뀌기 전 다시 누르면 finish 한 번 더 | Low | fixed | 201 뒤에는 finish를 다시 보내지 않음 | action-finish |
| 다시 제안 응답이 `finished`인데 S10에 머묾 | Medium | fixed | 요약으로 감 | action-regenerate |
| 응답에서 빠진 고른 카드를 앞에 붙여 순서가 어긋날 수 있음 | Medium | kept | 서버가 남긴 것을 늘 돌려줌. 고른 것을 잃지 않게 둔 방어 코드 | action-regenerate |
| `maxRegenerations` 디코딩 테스트 없음 | Low | kept | 옵셔널이라 옛 캐시와 호환, 키 이름은 서버와 같음 | action-regenerate |
| `.task` 취소가 요약 실패로 남아 다시 뜬 화면이 불러오지 않음 | Medium | fixed | 취소면 실패로 두지 않고 다시 뜰 때 다시 부름 | summary |
| 책 제목을 받지 못해도 요약은 그림 | Low | kept | 제목 줄만 빠짐. 재시도는 요약만 다시 받음 | summary |
| 부분실패: 권한 거절·이미 켬일 때 `{notificationAsked: true}` 실패를 삼킴 | Low | kept | 다음 세션에 한 번 더 묻는 정도. 묻기를 놓치는 쪽보다 낫다 | summary-notify |
| 대체 알림 시간 21:00을 코드에 둠 | Low | kept | `GET /me`를 받지 못할 때만 쓰는 화면 기본값, S17과 같음(V29b) | summary-notify |

## Not tested

- action-load: 응답 전 "다시 해 보기" 두 번은 테스트 없음(가드를 지워도 통과)
- action-load: 뷰와 `SessionFlowView`의 `.action` 연결은 테스트 없음
- action-load: 새 API의 JSON 디코딩(`sources` 없음, `text` null)은 테스트 없음
- action-finish: V38의 `String(describing: model)`은 타입 이름만 찍어 화면 모델 값의 누설은 확인하지 못함
- action-finish: 422로 다시 불러온 뒤 새 카드로 바뀌었는지, 그 뒤 저장이 새 키를 쓰는지는 확인하지 않음
- action-finish: finish 409 `INVALID_STATE`·`IDEMPOTENCY_KEY_REUSED`가 저장 실패 띠로 가는 것은 확인하지 않음
- action-regenerate: V20b의 "고른 것 0개"는 새 모델이라 늘 참
- action-regenerate: regenerate 404·409 `SUGGESTION_IN_PROGRESS` 분기와 둘 이상 고른 경우의 순서는 테스트 없음
- summary: `SummaryView`가 제목 줄·해보기 묶음을 모델 값대로 그리는지와 `SessionFlowView`의 `.summary` 연결은 테스트 없음
- summary: `.task` 취소 뒤 다시 부르는 것은 테스트 없음
- summary-notify: 시트 내림 바인딩이 `declineNotify`로 이어지는지와 시트 UI(휠 열기, 버튼 비활성)는 테스트 없음
- summary-notify: config가 없을 때 기본 단위, `GET /me` 대기 중 떠나기, 권한 대화상자 중 나중에는 테스트 없음

- settings-share: `ReviewTimeWheel`이 S17에서 `pickTime`으로 이어지는지는 머지된 `SettingsTimePickerTests`에 기댐
- settings-share: `requestAuthorization`이 던질 때 `NotificationPermission.granted`가 false인지는 테스트 없음
