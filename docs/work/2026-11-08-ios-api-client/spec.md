# Spec: iOS API 클라이언트 생성과 인증

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-foundation](../2026-11-08-ios-foundation/spec.md)
depends: 2026-11-08-common-openapi-export (`docs/common/openapi.yaml`을 만든다. 이 파일이 없으면 클라이언트를 만들 수 없다)
roadmap: none
linear: SEO-41
screens: none (시안 없음)

## Design

API 계약은 바꾸지 않는다. 서버 코드도 바꾸지 않는다.

### 놓는 곳

```
ios/Packages/APIClient/
├── Package.swift                     generator 플러그인, runtime, urlsession
├── Sources/APIClient/
│   ├── openapi.yaml                  docs/common/openapi.yaml의 사본(아래 "문서 사본")
│   ├── openapi-generator-config.yaml generate: [types, client], accessModifier: public
│   ├── APIService.swift              생성된 Client를 감싸 만든다
│   ├── Auth/                         AuthMiddleware, TokenRefresher, TokenStore, KeychainTokenStore, AuthEvent
│   ├── APIError.swift
│   └── Session/                      login, logout
└── Tests/APIClientTests/             가짜 ClientTransport로 돈다
scripts/sync_openapi.sh               사본을 다시 만든다(cp 한 줄)
```

### 흐름

```
화면 모델 ─→ APIService.client(생성된 Client)
                 └ AuthMiddleware
                     ├ 공개 호출(operationId가 PublicOperations에 있음: `authLogin`, `authRefresh`, `appConfigGet`) → 헤더 없이 보냄
                     ├ 나머지 → Authorization: Bearer <액세스 토큰>
                     └ 401 UNAUTHORIZED → TokenRefresher.refresh() → 같은 요청 1번 다시
                          TokenRefresher(actor): 진행 중인 갱신 Task를 하나만 둔다. 동시에 온 쪽은 그 Task를 기다린다
                          401을 받은 요청이 보낸 액세스 토큰이 지금 저장한 것보다 옛것이면 갱신하지 않고 지금 토큰으로 다시 보낸다
                          다시 보낼 때 본문과 헤더(`Idempotency-Key` 포함)는 첫 요청 그대로, `Authorization`만 바꾼다
                          갱신 401 REFRESH_TOKEN_INVALID → TokenStore.clear(), AuthEvent.loggedOut 1번
                          갱신 연결 실패 → APIError.network. 토큰은 그대로, 거듭 시도하지 않음
```

### 공개하는 것

| 이름 | 무엇 |
| --- | --- |
| `APIService` | `init(baseURL:tokenStore:transport:)`. `client`(생성된 `Client`), `events: AsyncStream<AuthEvent>`, `login(appleIdentityToken:)`, `logout()` |
| `APIError` | `.server(status: Int, code: String, message: String)`, `.network(underlying)`, `.loggedOut`, `.unexpected(status: Int)` |
| `APIError.from(_:)` | 생성된 응답의 `default(statusCode:, body)`를 `APIError`로 바꾸는 도우미 |
| `TokenStore` | 프로토콜. `load()`, `save(_:)`, `clear()`. 앱은 `KeychainTokenStore`, 테스트는 메모리 구현 |
| `AuthEvent` | `.loggedOut` |

- 기능별 묶음(예: `LibraryAPI` 프로토콜)은 화면 폴더가 이 위에 더한다(intent Out of scope). ADR 0030 "생성된 타입을 화면 모델에 바로 쓰지 않는다"는 그 폴더들이 지킨다.

### 문서 사본

- Swift 빌드 플러그인은 타깃 폴더 안의 `openapi.yaml`만 읽는다. 그래서 `docs/common/openapi.yaml`을 `Sources/APIClient/openapi.yaml`로 복사해 커밋한다.
- 두 파일이 바이트로 다르면 테스트(V1)가 실패하고, 메시지에 `scripts/sync_openapi.sh`를 적는다.

## Decisions

- 토큰은 키체인에 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`로 둔다. 잠긴 화면에서도 백그라운드 업로드(CAP-05)가 갱신할 수 있고, 백업과 새 기기로 옮겨 가지 않는다. 버린 것: `WhenUnlockedThisDeviceOnly`(잠긴 상태에서 업로드 실패), UserDefaults(암호화 안 됨) (위험: 인증)
- 갱신 응답이 끊기면 거듭 시도하지 않는다. `APIError.network`를 돌려주고, 다음 401 때 1번만 다시 갱신한다. 서버가 이미 토큰을 바꿨으면 그때 탈취 감지로 로그아웃될 수 있다. 드문 경우라 받아들인다. 서버 유예 시간은 `open-questions.md`에 이미 있는 후보로 둔다. 버린 것: 서버 유예 시간 폴더를 먼저 하기 (위험: 인증)
- `logout()`은 에러를 던지지 않는다. 서버 응답(204, 401, 5xx, 연결 실패)과 상관없이 저장소를 비우고 끝난다. 서버에 남은 리프레시 토큰은 만료까지 둔다. 저장한 토큰이 없으면 서버를 부르지 않는다.
- 로그아웃 요청이 401로 갱신된 뒤 다시 보낼 때는 본문 `refreshToken`도 갱신으로 받은 새 값으로 바꾼다. 옛 값은 이미 폐기돼 탈취로 보일 수 있다.
- 갱신은 401을 받은 뒤에만 한다. 만료 시각을 보고 미리 갱신하지 않는다(시계 오차를 다룰 일이 없다).
- 동시 갱신 막기는 `TokenRefresher` actor 하나로 한다. 앱 확장(extension)이 생기면 프로세스가 둘이 되므로 다시 본다(Deferred). (위험: 동시성, 묻지 않음)
- 공개 호출은 생성된 `operationId` 목록 `PublicOperations`로 가린다. 목록이 `openapi.yaml`의 `security: []`와 어긋나면 V3이 실패한다.
- 문서는 사본을 커밋하고 테스트로 맞춘다. 심볼릭 링크는 빌드 플러그인과 CI 체크아웃에서 동작을 확인하지 못했다.
- 생성 코드는 `public`으로 만든다. 화면 폴더가 앱 타깃에서 쓰려면 모듈 밖에서 보여야 한다(앱은 다른 모듈이다).
- 로그·에러 문자열에 토큰을 넣지 않는다(루트 `CLAUDE.md`). `APIError`·`AuthEvent`는 토큰을 갖지 않는다.
- 빌드 플러그인 때문에 `xcodebuild`에 `-skipPackagePluginValidation`이 필요하다. `/build`가 `ios/CLAUDE.md` 명령 절과 `.github/workflows/ios-ci.yml`의 빌드·테스트 명령에 더한다. 채점 파일이 아니다.
- 키체인 테스트는 가짜 대신 실제 키체인을 쓴다. 패키지 테스트에서 키체인 권한 오류(-34018)가 나면 그 테스트만 앱 테스트 타깃(`ChaekmeokjaTests`, 호스트 앱 있음)으로 옮기고 report.md에 적는다.
- 기능 ID는 `IOS`를 이어 쓴다(IOS-10 다음).
- Dependencies: `apple/swift-openapi-generator` 1.14.4 빌드 플러그인 (ADR 0030), `apple/swift-openapi-runtime` 1.13.4 (생성 코드의 런타임, `ClientMiddleware`), `apple/swift-openapi-urlsession` 1.4.0 (URLSession 전송). 셋 다 `from:`으로 `APIClient`의 `Package.swift`에만 둔다. 비교한 대안은 ADR 0030

<!-- 읽음: ADR 0030 (생성 도구), ios-foundation report Changes (달라진 것 없음), common-openapi-export spec과 #158 층 openapi.yaml (bearerAuth, ErrorResponse, 42개 operationId), conventions.md 인증·에러 표 (UNAUTHORIZED, REFRESH_TOKEN_INVALID), 2026-10-30-auth spec AUTH-02 (회전, 탈취 감지, 동시 갱신), risk.md 인증 줄, ios/CLAUDE.md, docs/dev/testing.md iOS 절, scripts/ship_check.py 채점 파일 목록, GitHub releases (세 패키지 최신 버전) -->

## Verify

- V1 (IOS-11) `Sources/APIClient/openapi.yaml`과 `docs/common/openapi.yaml` → 바이트가 같다. 대조군: 한 줄을 바꾼 사본과 비교하는 같은 검사 함수 → 다르다고 하고 메시지에 `sync_openapi.sh`가 있다
- V2 (IOS-11) 가짜 전송이 `GET /me`에 200과 사용자 JSON을 줌 → 생성된 `client.meMe()`(operationId `meMe`)이 `.ok`를 내고 본문의 `id`가 같다. 대조군: 필수 칸 `id`가 빠진 JSON → 디코딩 실패로 에러를 던진다
- V3 (IOS-12) `PublicOperations` 집합 → `openapi.yaml`에서 `security: []`인 operationId 집합과 같다
- V4 (IOS-12) 토큰을 저장한 뒤 `GET /me` → 요청 헤더 `Authorization: Bearer <저장한 액세스 토큰>` / 같은 상태에서 `POST /auth/refresh`, `GET /app-config` → `Authorization` 헤더 없음
- V5 (IOS-12) 저장한 토큰이 없을 때 `GET /me` → 서버로 보내지 않고 `APIError.loggedOut`. 가짜 전송 호출 0번
- V6 (IOS-13) `GET /me` 첫 응답 401 `UNAUTHORIZED`, 갱신 200, 두 번째 `GET /me` 200 → 호출 결과 200. 가짜 전송 호출 순서는 `GET /me`, `POST /auth/refresh`, `GET /me`. 두 번째 요청의 헤더는 새 액세스 토큰. 저장소에 새 리프레시 토큰
- V7 (IOS-13) 요청 5개가 동시에 401을 받음 → `POST /auth/refresh` 1번, 5개 모두 다시 보내 200. 대조군: 갱신이 끝난 뒤 새 토큰으로 보낸 요청이 401 → 갱신을 1번 더 부른다(합 2번)
- V18 (IOS-13) 요청 A가 옛 토큰으로 나간 뒤, 요청 B의 401로 갱신이 끝나고 A의 401이 도착 → A는 갱신 없이 새 토큰으로 다시 보내 200. 갱신 합 1번
- V19 (IOS-13) `Idempotency-Key: K`와 본문이 있는 `POST /books`가 401 → 갱신 → 다시 보냄 → 두 번째 요청의 `Idempotency-Key`는 K, 본문 바이트가 첫 요청과 같고 `Authorization`만 새 토큰. 대조군: 401 없이 보낸 요청도 K 그대로
- V8 (IOS-13) 401이 아닌 403 `FORBIDDEN`·404 → 갱신 0번, 그대로 `APIError.server`
- V9 (IOS-14) 갱신이 401 `REFRESH_TOKEN_INVALID` → 저장소가 빈다. `events`에 `.loggedOut` 1번. 원래 호출은 `APIError.loggedOut`
- V10 (IOS-14) 동시 요청 5개가 401을 받고 갱신이 `REFRESH_TOKEN_INVALID` → `.loggedOut`은 1번만, 갱신 1번
- V11 (IOS-14) 갱신 200 뒤 다시 보낸 요청이 또 401 → 갱신을 더 부르지 않는다(합 1번), 결과는 `APIError.server(status: 401, code: "UNAUTHORIZED", …)`
- V12 (IOS-13) 갱신 요청이 연결 실패(`URLError.notConnectedToInternet`) → 원래 호출은 `APIError.network`. 저장한 리프레시 토큰은 그대로, `.loggedOut` 없음, 갱신 시도 1번
- V20 (IOS-13) V12 뒤 두 번째 `GET /me`가 401, 갱신 200 → 결과 200, 갱신 합 2번(V12에서 1번, 여기서 1번). 한 호출 안에서 갱신을 거듭 부르지 않는다
- V21 (IOS-14) V9 뒤 이어서 `GET /me` → 가짜 전송 호출 0번, `APIError.loggedOut`, `.loggedOut` 이벤트는 더 오지 않는다(합 1번)
- V13 (IOS-15) `default` 응답 409 `{"code":"BOOK_DUPLICATE","message":"이미 있는 책이에요"}` → `APIError.server(status: 409, code: "BOOK_DUPLICATE", message: "이미 있는 책이에요")`. 전송이 `URLError`를 던짐 → `APIError.network`. 대조군: 본문이 `ErrorResponse`가 아닌 500 → `APIError.unexpected(status: 500)`
- V14 (IOS-16) `login(appleIdentityToken:)`에 가짜 전송이 토큰 응답 200 → `POST /auth/{provider}/login`(provider `apple`, operationId `authLogin`) 본문 `token`이 넘긴 값. 저장소에 받은 액세스·리프레시 토큰. 대조군: 401 `PROVIDER_TOKEN_INVALID` → 저장소는 빈 채, `APIError.server`
- V15 (IOS-16) `logout()` → `POST /auth/logout` 본문 `refreshToken`이 저장한 값, 헤더에 액세스 토큰. 응답 204 뒤 저장소가 빈다. 서버가 연결 실패이거나 500이어도 저장소는 비고 `logout()`은 에러 없이 끝난다. 저장한 토큰이 없으면 서버 호출 0번
- V22 (IOS-16) `logout()` 첫 응답 401 `UNAUTHORIZED`, 갱신 200 → 다시 보낸 `POST /auth/logout` 본문 `refreshToken`이 갱신으로 받은 새 값(옛 값 아님), 204 뒤 저장소 빔. 대조군: 액세스 토큰이 유효하면 갱신 0번, 본문은 저장한 값
- V16 (IOS-16) `KeychainTokenStore`에 저장 → 새 `KeychainTokenStore` 인스턴스(같은 서비스 이름)의 `load()`가 같은 토큰. `clear()` 뒤 `load()` → nil. 저장한 항목의 접근성 속성 → `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`
- V17 (IOS-12~16) V6·V9·V14 시나리오 뒤 `APIError`·`AuthEvent` 값의 `String(describing:)` → 액세스 토큰과 리프레시 토큰 문자열을 포함하지 않는다

## Deferred

- 서버 갱신 유예 시간: `open-questions.md`의 후보. 갱신 응답이 끊겨 로그아웃되는 일이 보이면 서버 폴더로 한다.
- 앱 확장이 생기면 동시 갱신 막기를 프로세스 사이로 넓힌다(공유 키체인과 잠금).
- 기능별 호출 묶음과 앱 모델, app-config 캐시와 S19, Apple 로그인 창, 기기 등록, 업로드와 `Idempotency-Key` 보관: intent Out of scope의 각 화면 폴더.
- 빌드 플러그인이 CI를 크게 늦추면 생성 코드를 커밋하는 방식을 본다(ADR 0030 재검토 조건).
