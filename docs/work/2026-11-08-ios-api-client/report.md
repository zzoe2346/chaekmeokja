# Report: iOS API 클라이언트 생성과 인증

plan: [plan.md](plan.md) · Stack: #176~#181 (먼저 머지: #175)

Stopped: none
Reviewed: 2026-11-17

## Read first
- ship: `FAIL #177(generated-client) 3 고칠 수 없는 곳을 바꿨다(M): .github/workflows/ios-ci.yml`, `(A): scripts/sync_openapi.sh`. #175가 같은 바이트를 담는다. #175 머지 → `gh stack rebase` → 다시 `/ship`이면 빠진다
- ship: 스크립트 의심 검사 red. `FAIL #181(login-logout) red 구현 전 실행이 안 됐다: 이 커밋이 더한 @DisplayName·@Test("…")가 없다(공통 도우미 밖)`. 다른 층도 센 수가 모자란다(#178 2/4, #179 1/8, #180 1/3). `scripts/test_names.py`가 `@Test("…")`를 한 줄에서만 읽는데, 긴 이름은 swift-format이 `@Test(` 다음 줄로 감싼다. 같은 테스트는 CI JUnit에서 이름대로 돌았다(`PASS stack V Verify 22개 중 22개`), 각 층 테스트 커밋에서 이 Mac의 `xcodebuild test`는 모두 실패했다(`/build` 기록)
- build: `.github/workflows/ios-ci.yml`(`-skipPackagePluginValidation`)과 `scripts/sync_openapi.sh`는 `/ship` 검사 3이 작업 폴더에서 막는 곳이라 폴더 없는 PR #175로 나눴다. 스택의 같은 변경은 #175와 바이트가 같아 rebase하면 빠진다. #175가 머지되기 전에는 `/ship`이 검사 3에서 걸린다. spec "놓는 곳"·Decisions가 이 두 곳을 스택에 두라고 한 것과 다르다
- design: 토큰을 키체인 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`로 둔다 (spec Decisions, 위험: 인증)
- design: 갱신 응답이 끊기면 거듭 시도하지 않고 다음 401 때 다시 갱신한다. 서버가 이미 토큰을 바꿨으면 로그아웃될 수 있다 (spec Decisions, 위험: 인증)
- design: 동시 갱신 막기는 `TokenRefresher` actor 하나. 앱 확장이 생기면 다시 본다 (spec Decisions, 위험: 동시성)

## Assumptions
- slice: 생성된 호출이 던지는 `ClientError`는 `APIError.from(_ error:)`가 벗겨 `APIError`로 바꾼다. 미들웨어가 던진 `APIError`는 그대로, `URLError`는 `.network`, 응답이 있는데 본문 디코딩이 실패하면 `.unexpected(status:)` (spec은 `default` 응답 도우미만 적었고, V5·V12·V13은 던진 에러를 `APIError`로 본다)
- slice: V11은 IOS-14 줄이지만 단위 3(갱신)에 둔다. "다시 보낸 요청의 401은 갱신하지 않는다"는 갱신을 만드는 단위에서 처음 나온다
- slice: `KeychainTokenStore`(V16)는 `TokenStore`가 처음 생기는 단위 2에 둔다

## Changes
- ship: 검사 3 #175(CI 플래그, `scripts/sync_openapi.sh`)와 #183(여러 줄 `@Test(` 읽기)이 main에 머지된 뒤 스택을 rebase했다. 스택의 같은 바이트 변경은 빠졌다
- generated-client: `ios/Chaekmeokja.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`를 커밋한다. 세 패키지와 따라오는 패키지 버전을 고정한다 (plan Touches에 없던 파일)
- generated-client: `APIError.network`의 값은 `URLError.Code`로 둔다. 원래 에러를 통째로 두면 `ClientError` 설명에 요청 헤더가 섞일 수 있다
- auth-header: V16(키체인)은 패키지 테스트에서 `-34018`(키체인 권한 없음)이 나서 앱 테스트 타깃 `ios/ChaekmeokjaTests/KeychainTokenStoreTests.swift`로 옮겼다(spec Decisions). 테스트 커밋을 올리기 전에 고쳐 처음부터 그 자리에 둔다
- token-refresh: V19는 `POST /books` 대신 `photoRegister`(`POST /sessions/{sessionId}/photos`)로 확인한다. openapi.yaml의 `bookAdd`에는 `Idempotency-Key` 헤더가 없다. 재전송 코드는 operation과 상관없이 같다
- login-logout: `login(appleIdentityToken:)`은 값을 돌려주지 않는다(spec이 반환을 정하지 않음). S01 화면이 `isNewUser`가 필요하면 그 폴더에서 더한다

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| `-skipPackagePluginValidation`이 모든 SwiftPM 플러그인의 신뢰 확인을 건너뛴다 | Medium | kept | spec Decisions가 정한 옵션이다. 플러그인 버전은 `Package.resolved`가 고정해, 바뀌는 것은 갱신 PR에서만 보인다 | generated-client |
| 취소(`CancellationError`)가 `.network(.unknown)`이 된다 | Low | kept | spec의 `APIError` 네 케이스에 취소가 없다. 화면이 취소를 따로 다뤄야 하면 화면 폴더에서 더한다 | generated-client |
| 200인데 디코딩 실패면 `.unexpected(status: 200)` | Low | kept | 계약과 다른 응답이라는 뜻은 맞고 토큰·본문을 담지 않는다 | generated-client |
| `OpenAPIDocument.compare`의 파일 못 읽음 분기에 테스트가 없다 | Low | kept | 사본이 없으면 빌드 플러그인이 먼저 실패한다 | generated-client |
| `KeychainTokenStore.save`가 쓰기 실패를 버린다. 갱신한 리프레시 토큰을 못 쓰면 다음 갱신이 옛 토큰을 써 탈취로 보일 수 있다 | Medium | kept | spec의 `TokenStore`는 던지지 않는다. `AfterFirstUnlockThisDeviceOnly`라 앱이 도는 동안 쓰기 실패는 드물다 | auth-header |
| `KeychainTokenStore.load`가 읽기 실패(첫 잠금 해제 전 등)도 nil로 돌려 `APIError.loggedOut`이 된다 | Medium | kept | 미들웨어는 이때 저장소를 지우거나 `.loggedOut` 이벤트를 내지 않는다. 지우는 것은 갱신이 `REFRESH_TOKEN_INVALID`일 때뿐이라 토큰은 남는다 | auth-header |
| `dump`·`Mirror`로는 `Tokens` 필드가 보인다 | Low | kept | `description`은 가린다. 로그에 `Tokens`를 넘기는 코드가 없다 | auth-header |
| `APIService`의 `tokenStore`·`eventContinuation`을 아직 쓰지 않는다 | Low | kept | 단위 3~5가 쓴다 | auth-header |
| 로그아웃 재전송이 옛 리프레시 토큰을 보낼 자리(`retryBody`) | Medium | fixed | 죽은 도우미를 지웠다. 본문 교체는 단위 5(V22)가 더한다 | token-refresh |
| `REFRESH_TOKEN_INVALID`면 저장소를 비우지 않는다 | Medium | fixed | 단위 4가 비우고 `.loggedOut`을 한 번 낸다(V9·V10·V21) | refresh-logged-out |
| `inFlight`를 첫 호출자가 `await` 뒤에 비워, 그 사이 온 호출이 끝난 결과를 받는다 | Medium | fixed | 갱신 `Task` 안에서 끝나는 순간 비운다 | token-refresh |
| 요청·응답 본문을 메모리에 전부 받는다 | Low | kept | 이 클라이언트는 JSON만 보낸다. 사진은 presigned URL | token-refresh |
| `UNAUTHORIZED`가 아닌 401은 갱신하지 않는 분기에 테스트가 없다 | Low | kept | spec 동작과 같고 Verify에 없다 | token-refresh |
| 갱신이 `REFRESH_TOKEN_INVALID`가 아닌 401·5xx면 저장소를 두고 다음 401에 다시 갱신한다 | Medium | kept | spec은 그 코드만 로그아웃으로 정했다. 다른 코드에 지우면 서버 일시 장애로 로그아웃된다 | refresh-logged-out |
| 갱신 401 본문이 `ErrorResponse`가 아니면 저장소를 두고 `APIError.from`으로 끝난다 | Low | kept | 같은 이유 | refresh-logged-out |
| `logout()` 중에 `login()`이 끝나면 새 토큰이 지워질 수 있다 | Medium | kept | 두 호출을 겹쳐 부르는 화면이 아직 없다. 로그인 화면 폴더에서 직렬화를 정한다 | login-logout |
| 갱신 거절 경로의 `logout()`이 `.loggedOut`을 한 번 더 낼 수 있다 | Low | kept | 저장소는 어차피 비고, 이벤트는 로그인 화면으로 보내는 신호일 뿐이다 | login-logout |
| `KeychainTokenStore.save` 실패를 `login`이 모른다 | Low | kept | auth-header의 같은 줄과 같은 판단 | login-logout |

## Not tested
- generated-client: V13은 `.network`의 `URLError` 코드까지는 보지 않는다(케이스만)
- generated-client: 미들웨어가 던진 `APIError`를 `ClientError`에서 벗기는 경로는 단위 2 이후 V5·V12가 본다
- generated-client: V2는 `GET /me`만 본다. 다른 operation은 컴파일로만 확인한다
- auth-header: `authLogin`에 헤더가 안 붙는 것은 V3 집합 비교로만 본다
- auth-header: 같은 키체인 항목에 두 번 `save()`하는 경로와 서비스 이름별 격리
- auth-header: 키체인 항목이 손상됐을 때 `load()`가 nil
- token-refresh: V8은 구현 전에도 통과한다(갱신 0번을 보는 부정 테스트). 401 아닌 응답을 그대로 두는 동작은 앞 단위에도 있었다
- token-refresh: 401이지만 `code`가 `UNAUTHORIZED`가 아니거나 본문이 JSON이 아닌 경우
- token-refresh: 갱신 200의 본문 디코딩 실패, 동시 5개 중 갱신 network 실패 때 대기자 모두 같은 에러
- refresh-logged-out: 갱신이 `REFRESH_TOKEN_INVALID` 아닌 401로 실패할 때 저장소·이벤트가 그대로인지(코드 비교를 빼도 V9·V10·V21은 통과)
- refresh-logged-out: 이벤트 수는 200ms 동안 모은 것만 센다
- login-logout: 다시 보낸 로그아웃도 401일 때, 갱신 거절 중 `logout()`의 이벤트
- login-logout: V17은 `APIError`·`AuthEvent`만 본다. `Tokens` 출력은 보지 않는다
