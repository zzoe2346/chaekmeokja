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
- generated-client: `ios/Chaekmeokja.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`를 커밋한다. 세 패키지와 따라오는 패키지 버전을 고정한다 (plan Touches에 없던 파일)
- generated-client: `APIError.network`의 값은 `URLError.Code`로 둔다. 원래 에러를 통째로 두면 `ClientError` 설명에 요청 헤더가 섞일 수 있다

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| `-skipPackagePluginValidation`이 모든 SwiftPM 플러그인의 신뢰 확인을 건너뛴다 | Medium | kept | spec Decisions가 정한 옵션이다. 플러그인 버전은 `Package.resolved`가 고정해, 바뀌는 것은 갱신 PR에서만 보인다 | generated-client |
| 취소(`CancellationError`)가 `.network(.unknown)`이 된다 | Low | kept | spec의 `APIError` 네 케이스에 취소가 없다. 화면이 취소를 따로 다뤄야 하면 화면 폴더에서 더한다 | generated-client |
| 200인데 디코딩 실패면 `.unexpected(status: 200)` | Low | kept | 계약과 다른 응답이라는 뜻은 맞고 토큰·본문을 담지 않는다 | generated-client |
| `OpenAPIDocument.compare`의 파일 못 읽음 분기에 테스트가 없다 | Low | kept | 사본이 없으면 빌드 플러그인이 먼저 실패한다 | generated-client |

## Not tested
- generated-client: V13은 `.network`의 `URLError` 코드까지는 보지 않는다(케이스만)
- generated-client: 미들웨어가 던진 `APIError`를 `ClientError`에서 벗기는 경로는 단위 2 이후 V5·V12가 본다
- generated-client: V2는 `GET /me`만 본다. 다른 operation은 컴파일로만 확인한다
