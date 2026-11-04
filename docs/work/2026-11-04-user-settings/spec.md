# Spec: 내 정보·설정·기기·계정 삭제와 가입 동의 기록

intent: [intent.md](intent.md) · previous: [`2026-10-30-settings`](https://github.com/zzoe2346/chaekmeokja/blob/88ea99ea0a730da4da247c9806ae6c38a6310d2b/docs/work/2026-10-30-settings/spec.md), [`2026-10-30-auth`](../2026-10-30-auth/spec.md) AUTH-04

옛 기획의 해석(2026-11-02 사람 답)은 아래에서 바꾼 것 말고 그대로 이어받는다. 이 폴더가 SET-01~05와 AUTH-04의 기준 문서다.

## Design

### GET /me

```json
{
  "id": "us_4kd9...", "providers": ["apple"], "emailMasked": "tj***@icloud.com",
  "settings": { "reviewEnabled": false, "reviewTime": "21:00", "timeZone": "Asia/Seoul", "hidePreview": false },
  "onboarding": { "notificationAsked": false },
  "agreements": { "ageConfirmedAt": "2026-11-04T01:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
}
```

- 가입할 때 `reviewTime`·`timeZone`을 설정의 처음 값으로 채운다(`chaekmeokja.policies`). `reviewEnabled`·`hidePreview`·`notificationAsked`는 false(D04).
- `emailMasked`: `@` 앞의 앞 두 글자 + `***` + `@도메인`. 앞부분이 두 글자 이하면 첫 글자만 남긴다(`ab@x.com`, `a@x.com` → `a***@x.com`). 이메일이 없으면 `null`(키는 있다).
- `agreements`: 가장 최근 기록. 없으면 `null`(키는 있다).

### PATCH /me/settings (SET-01, SET-02, ACT-06)

```json
{ "reviewEnabled": true, "reviewTime": "08:30", "timeZone": "Asia/Seoul", "hidePreview": true, "notificationAsked": true }
```

- 보낸 칸만 바꾼다. 모두 선택이고 `{}`는 아무것도 바꾸지 않는다. 보낸 칸이 `null`이면 422 `VALIDATION_FAILED`(지울 수 없다).
- `reviewTime`: `"HH:mm"`(24시간, 두 자리), 분은 알림 시각 단위(30분)의 배수만 받는다. 아니면 422 `VALIDATION_FAILED`이고 바뀌지 않는다. 맞추어 주지 않는다.
- `timeZone`: IANA 이름만. 모르면 422 `VALIDATION_FAILED`. 시간대를 바꿔도 `reviewTime`(현지 시각)은 그대로다.
- 성공은 200, 본문은 `GET /me`와 같다.
- 서로 다른 칸을 보낸 요청이 동시에 와도 모두 반영된다.

### PUT /me/devices/{deviceId} · DELETE (RVW-01 등록, SET-04)

```json
// PUT 요청
{ "platform": "ios", "pushToken": "a1b2...", "appVersion": "1.0.0" }
```

- `deviceId`는 앱이 처음 설치 때 만든 UUID. UUID가 아니면 422 `VALIDATION_FAILED`.
- PUT: `platform`은 `ios`만, `pushToken`·`appVersion`은 빈 값이 아니어야 한다. 아니면 422 `VALIDATION_FAILED`. 성공은 새로 만들어도 덮어써도 204.
- 같은 `deviceId`가 다른 계정에 있으면 이 계정으로 옮긴다(계정을 바꿔 로그인한 폰). 같은 `deviceId`의 PUT이 동시에 와도 행은 하나다.
- DELETE: 204. 등록하지 않았거나 이미 해제한 기기, 다른 계정의 기기는 404 `NOT_FOUND`. 앱은 로그아웃 중 404를 무시한다.

### DELETE /me (SET-05, P-DATA-01)

```json
{ "confirm": "DELETE", "reason": { "code": "not_using", "text": "..." } }
```

- `confirm`은 정확히 `"DELETE"`. 없거나 다르면 422 `VALIDATION_FAILED`이고 지우지 않는다.
- `reason`은 선택. `code`는 `not_using`·`missing_feature`·`privacy`·`hard_to_use`·`other` 중 하나, `text`는 0~사유 최대 길이(200자, 한글 한 글자를 1자로). 틀리면 422 `VALIDATION_FAILED`이고 지우지 않는다.
- 한 트랜잭션에서 아래를 모두 하거나 하나도 하지 않는다.
  - user: `users.deleted_at`을 찍고 `users.email`을 지운다. 그 계정의 기기를 지운다. 사유를 사용자 ID 없이 `account_deletion_reasons`에 남긴다(`deleted_on`은 UTC 날짜).
  - auth: 그 계정의 리프레시 토큰을 모두 폐기하고(`revoked_reason = account_deleted`), 공급자 연결(`auth_providers`)을 지운다. 지우기 전에 암호화한 애플 리프레시 토큰을 꺼내 돌려준다.
- 커밋한 뒤, 202를 돌려주기 전에 애플 토큰 해지(`POST {revoke-uri}`, `token_type_hint=refresh_token`)를 부른다. 실패해도 202이고, 예외 종류만 로그에 남긴다.
- 202 본문은 없다. 그 뒤에는 이미 나간 액세스 토큰도 401 `UNAUTHORIZED`, 모든 기기의 리프레시 토큰은 401 `REFRESH_TOKEN_INVALID`.
- 같은 공급자로 다시 로그인하면 새 계정이다(D02).
- 사진·문장·해보기의 완전 삭제(7일 안)는 그 데이터를 가진 모듈이 `users.deleted_at`이 찍힌 계정을 `UserAccounts`로 찾아 한다. 이번에는 사용자 행을 지우지 않는다.

### POST /me/agreements (AUTH-04)

```json
// 요청
{ "ageConfirmed": true, "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
// 200: GET /me의 agreements와 같은 모양
```

- `ageConfirmed`가 `true`가 아니거나 없으면 422 `VALIDATION_FAILED`.
- 두 버전은 서버 설정의 지금 버전과 같아야 한다. 없거나 다르면 422 `VALIDATION_FAILED`이고 아무것도 남기지 않는다. 앱은 `/app-config`를 다시 받는다.
- 서버 시각(초 단위 UTC)으로 `user_agreements`에 한 줄씩 쌓는다. 덮어쓰지 않는다.
- 서버는 다른 API를 막지 않는다. 앱이 이 화면을 지나야 서재로 간다. 앱은 `GET /me`의 `agreements`가 `null`이거나 버전이 `/app-config`와 다르면 이 화면을 띄운다.

### 인증: 지운 계정 막기

- auth 보안 설정이 JWT 검증 뒤 `UserAccounts`로 살아 있는 계정인지 본다. 없거나 `deleted_at`이 찍혔으면 401 `UNAUTHORIZED`.
- `UserAccounts`·`MeService`는 지운 계정을 찾지 않는다.

### GET /app-config에 더하는 것

```json
{
  "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" },
  "policies": { "...": "...", "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200 }
}
```

### 설정 (`application.yml`)

| 이름 | 값 | 앱에 | 근거 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.default-review-time` | `21:00` | 아니오 | P-RVW-01 |
| `chaekmeokja.policies.default-time-zone` | `Asia/Seoul` | 아니오 | SET-01 처음 값 |
| `chaekmeokja.policies.review-time-step-minutes` | `30` | 예 | SET-01 |
| `chaekmeokja.policies.deletion-reason-max-length` | `200` | 예 | SET-05 |
| `chaekmeokja.policies.account-purge-within` | `7d` | 아니오 | P-DATA-01. 지울 모듈이 쓴다 |
| `chaekmeokja.app.terms-version`, `privacy-version` | 지금 약관·처리방침 버전 | 예(`agreements`) | AUTH-04 |
| `chaekmeokja.auth.apple.revoke-uri` | `https://appleid.apple.com/auth/revoke` | 아니오 | D01. 테스트가 가짜 애플로 돌린다 |

### 데이터 (`V3__user_settings.sql`, 새 표만)

- `devices`: `id`(text, 앱의 UUID) PK, `user_id`, `platform`, `push_token`, `app_version`, `created_at`, `updated_at`. `user_id` 인덱스.
- `user_agreements`: `id`, `user_id`, `age_confirmed_at`, `terms_version`, `privacy_version`, `created_at`. `(user_id, id)` 인덱스.
- `account_deletion_reasons`: `id`, `code`, `text`, `deleted_on`. `user_id` 없음.
- `users`의 칸은 그대로다. 출시 전이라 이미 있는 행의 `review_notify_at`·`time_zone`을 채우지 않는다.

### 모듈

- 위 세 표와 API는 user 모듈. user는 계정 삭제 때 auth 쪽 일을 인터페이스(`LinkedProviders`와 같은 방식)로 부르고, auth가 구현한다.
- 애플 해지 호출은 auth의 애플 클라이언트에 둔다(교환과 같은 client_secret, 시간 초과 5초).

### 같이 고칠 문서

- `common/conventions.md`: `/app-config` 예시(`agreements`, 새 `policies` 두 칸)
- `common/data-model.md`: `DEVICES.platform`, `REFRESH_TOKENS.revoked_reason`에 `account_deleted`, 세 표가 `V3`에서 생겼다는 설명

### 이미 나간 앱

- 나간 앱이 없다. `/app-config`와 `GET /me`는 칸을 늘리기만 한다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | SET-01~05, AUTH-04, 기기 등록, `notificationAsked`를 한 폴더에 | 나누면 `GET /me` 계약이 두 곳에 갈라진다 |
| 기기 등록 | 여기서 등록·해제 모두 | 해제만 하면 SET-04를 확인할 기기를 만들 수 없다 |
| 계정 삭제 범위 | 요청 때 할 일까지. 완전 삭제는 각 모듈 | 지울 표가 아직 없고, 뒤쪽 작업은 잠정 ADR 0011에 기댄다 |
| 정책 숫자 | `chaekmeokja.policies`에, 앱이 쓰는 두 값은 `/app-config`로 | 루트 규칙(정책 숫자를 코드에 박지 않는다) |
| [위험: 동시성] 동시 PATCH | 사용자 행 `SELECT … FOR UPDATE` 뒤 수정. `DELETE /me`도 같은 잠금 | `@DynamicUpdate`는 동작이 코드에 안 보이고, `@Version`은 진 쪽이 실패해 "모두 반영"과 맞지 않는다 |
| [위험: 동시성] 삭제와 토큰 갱신이 겹칠 때 | auth의 구현이 `UserTokenLock`을 잡고 폐기한다 | 잠그지 않으면 동시 갱신이 만든 새 리프레시 토큰이 살아남는다 |
| [위험: 인증] 지운 계정의 액세스 토큰 | 보안 설정 한 곳에서 요청마다 계정 확인 | 만료까지 두면 모듈마다 거르기를 잊을 수 있다. 요청마다 유일 인덱스 조회 한 번을 받아들인다 |
| [위험: 외부호출] 애플 해지 | 커밋 뒤, 202 전에 한 번. 실패해도 202 | 실패 때 삭제를 막으면 애플 장애로 탈퇴를 못 한다. 뒤에서 다시 시도는 토큰을 따로 남기고 작업 큐가 필요하다 |
| [위험: 부분실패] 모듈 사이 삭제 | 한 트랜잭션 + 인터페이스. 나중 모듈은 `deleted_at`으로 찾는다 | 이벤트 발행 기록은 듣는 쪽이 없고 ADR 0013(잠정)을 앞당긴다 |
| [위험: 권한] 다른 계정의 `deviceId` 등록 | 이 계정으로 옮긴다 | 409면 로그아웃 때 해제에 실패한 폰이 다시 등록할 수 없다. `deviceId`는 임의 UUID라 남이 알기 어렵다 |
| 약관 버전 | 서버 설정이 지금 버전을 알고 `/app-config`로 내려준다. 다르면 422 | 받은 문자열만 기록하면 약관을 바꿀 때마다 앱 업데이트가 필요하다 |
| 이메일 한 글자 앞부분 | `a***@x.com` | 본인에게만 보이는 값이다 |
| PATCH 응답 | 200 + `GET /me` 본문 | 옛 답은 본문을 정하지 않아 계약에 빈 곳이 있었다. 204면 앱이 다시 불러야 한다 |

## Verify

모두 HTTP 입구에서 확인한다. 옛 [settings plan](https://github.com/zzoe2346/chaekmeokja/blob/88ea99ea0a730da4da247c9806ae6c38a6310d2b/docs/work/2026-10-30-settings/plan.md)·[auth plan](../2026-10-30-auth/plan.md)의 대조표를 출발점으로 쓴다.

- `GET /me` (SET-01·03, AUTH-04): 처음 값 네 개와 `notificationAsked` false, `agreements` null. `emailMasked`는 `reader…`, `abc`, `ab`, `a`, 이메일 없음
- `PATCH /me/settings` (SET-01·02, ACT-06)
  - 칸 하나씩 보내면 나머지는 그대로이고, 응답이 `GET /me`와 같다
  - `reviewTime` 경계: `00:00`·`23:30` 통과, `08:15`·`08:29`·`08:31`·`23:59`·`24:00`·`0830`·`null` 거절
  - `timeZone`: `America/New_York` 통과, `Mars/Olympus` 거절, 바꿔도 `reviewTime`은 그대로
  - 동시: 칸이 다른 PATCH 네 개를 동시에 출발 × 10회, 모두 반영
- `PUT`·`DELETE /me/devices/{deviceId}` (RVW-01, SET-04)
  - 등록 204, 덮어쓰기 204
  - 검증 422: UUID 아님, `platform` `android`, `pushToken` 빈 값
  - 해제 204, 다시 해제 404, 등록하지 않은 기기 404
  - A의 기기를 B가 해제하면 404, 그 뒤 A가 해제하면 204
  - A가 등록한 기기를 B가 등록하면 204, 그 뒤 A가 해제하면 404
  - 같은 `deviceId` PUT을 동시에 보내도 모두 2xx, 해제는 한 번만 204
- `DELETE /me` (SET-05, P-DATA-01)
  - 202 뒤 같은 기기와 다른 기기의 액세스 토큰은 401 `UNAUTHORIZED`, 리프레시 토큰은 401 `REFRESH_TOKEN_INVALID`
  - 같은 애플로 다시 로그인하면 `isNewUser` true, 다른 id, 처음 값, `agreements` null
  - 가짜 애플이 해지 요청을 정확히 한 번 받는다
  - 가짜 애플이 실패해도 202이고 계정은 지워진다
  - 사유: code 다섯 개, `text` 200자 통과. `confirm` 없음·`delete`, `text` 201자, code `bored`는 422이고 계정은 그대로
  - 지운 계정의 기기가 없어진다(다른 계정이 그 `deviceId`를 등록하면 새로 생긴다)
  - 동시: 삭제와 같은 계정의 토큰 갱신을 겹쳐 보내도, 202 뒤 살아 있는 리프레시 토큰이 없다
- `POST /me/agreements` (AUTH-04)
  - 3분 5초 뒤 확인하면 `ageConfirmedAt`은 초 단위 UTC, `GET /me`와 같다
  - 422이고 `agreements`는 여전히 null: `ageConfirmed` false·없음, 버전 없음, 버전이 지금 설정과 다름
  - 설정 버전을 바꾸고 다시 확인하면 `GET /me`가 새 기록을 보여 준다
- `GET /app-config`: `agreements` 두 버전과 새 `policies` 두 칸이 설정과 같다
- 로그인 필요: 다섯 API 모두 토큰 없음·발급하지 않은 토큰이면 401 `UNAUTHORIZED`
- 로그와 이벤트: 해지 실패 로그에 토큰·응답 본문이 없다(코드 리뷰)

## Deferred

- 애플 해지 실패 뒤 다시 시도. 실패가 실제로 보이면 작업 큐(ADR 0011)와 함께 정한다
- 사진·문장·해보기·이벤트의 완전 삭제(7일, P-DATA-01)와 `AccountDeleted` 이벤트를 둘지: session-capture 때
- 사용자 행(`users`) 자체를 언제 지울지: 마지막으로 지울 모듈이 생길 때
- 완전 삭제 기간과 따로 받아야 할 동의 항목: 법적 검토 뒤(`open-questions.md`에 있다)
- 공급자가 여럿일 때 생기는 장면(SET-03 여러 공급자, SET-05 D02의 다른 공급자): 두 번째 공급자 단계
- 같은 계정 `DELETE /me`가 동시에 두 번 올 때: 행 잠금으로 두 번째는 401이 될 것으로 보지만 테스트는 하지 않는다
