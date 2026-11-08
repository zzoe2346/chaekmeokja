# Report: iOS API 클라이언트 생성과 인증

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 토큰을 키체인 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`로 둔다 (spec Decisions, 위험: 인증)
- design: 갱신 응답이 끊기면 거듭 시도하지 않고 다음 401 때 다시 갱신한다. 서버가 이미 토큰을 바꿨으면 로그아웃될 수 있다 (spec Decisions, 위험: 인증)
- design: 동시 갱신 막기는 `TokenRefresher` actor 하나. 앱 확장이 생기면 다시 본다 (spec Decisions, 위험: 동시성)

## Assumptions
- slice: 생성된 호출이 던지는 `ClientError`는 `APIError.from(_ error:)`가 벗겨 `APIError`로 바꾼다. 미들웨어가 던진 `APIError`는 그대로, `URLError`는 `.network`, 응답이 있는데 본문 디코딩이 실패하면 `.unexpected(status:)` (spec은 `default` 응답 도우미만 적었고, V5·V12·V13은 던진 에러를 `APIError`로 본다)
- slice: V11은 IOS-14 줄이지만 단위 3(갱신)에 둔다. "다시 보낸 요청의 401은 갱신하지 않는다"는 갱신을 만드는 단위에서 처음 나온다
- slice: `KeychainTokenStore`(V16)는 `TokenStore`가 처음 생기는 단위 2에 둔다

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
