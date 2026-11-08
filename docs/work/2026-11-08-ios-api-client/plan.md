# Plan: iOS API 클라이언트 생성과 인증

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- `ios/Packages/APIClient`는 `APIClient.moduleName` 상수와 IOS-01 V5 테스트뿐. 앱 프로젝트는 이미 패키지 참조와 `Packages` 그룹에 이 패키지를 넣었다.
- `docs/common/openapi.yaml`은 main에 있다(#155~#158). `security: []`는 `appConfigGet`, `authRefresh`, `authLogin` 셋.
- 열린 PR은 #172(lessons 한 줄)뿐, 이 일과 겹치지 않는다. 먼저 머지할 PR 없음.

## Shape
- `Package.swift`: `swift-openapi-generator` 플러그인, `OpenAPIRuntime`, `OpenAPIURLSession`. 타깃 폴더에 `openapi.yaml`(사본), `openapi-generator-config.yaml`(`types`, `client`, `accessModifier: public`).
- `OpenAPIDocument.compare(packageCopy:source:) -> String?`: 바이트가 다르면 `sync_openapi.sh`를 담은 메시지(V1). `scripts/sync_openapi.sh`가 사본을 만든다.
- `APIService(baseURL:tokenStore:transport:)`: `client`, `events`, `login(appleIdentityToken:)`, `logout()`. 미들웨어는 `AuthMiddleware` 하나.
- `APIError`: `.server(status:code:message:)`, `.network`, `.loggedOut`, `.unexpected(status:)`. `APIError.from(_ error: any Error)`가 생성 코드의 `ClientError`를 벗겨 바꾸고, `APIError.from(statusCode:body:)`가 `default` 응답을 바꾼다.
- `TokenStore`(`load`/`save`/`clear`), `Tokens`(액세스·리프레시), `InMemoryTokenStore`, `KeychainTokenStore(service:)`.
- `PublicOperations.ids: Set<String>`, `TokenRefresher`(actor), `AuthEvent.loggedOut`.
- `xcodebuild`에 `-skipPackagePluginValidation`: `ios/CLAUDE.md` 명령 절과 `ios-ci.yml`.

## Verify
- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`-skipPackagePluginValidation` 포함).
- 단위별: 같은 테스트 명령에 `-only-testing:APIClientTests/<스위트>`.

## Units

### 1. 서버 계약으로 만든 클라이언트가 호출과 에러를 낸다
- Branch: generated-client
- Depends on: none
- Done when: IOS-11, IOS-15
- Tests: V1, V2, V13
- Touches: iOS APIClient 패키지(Package.swift, 생성 설정, 에러), `scripts/`, `ios/CLAUDE.md` 명령 절, `.github/workflows/ios-ci.yml`
- Risk: 계약
- Size: M

### 2. 로그인한 요청에 토큰이 붙고, 토큰은 키체인에 남는다
- Branch: auth-header
- Depends on: 1
- Done when: IOS-12, IOS-16(토큰 저장 유지)
- Tests: V3, V4, V5, V16
- Touches: iOS APIClient Auth(미들웨어, 토큰 저장소)
- Risk: 인증, 데이터노출
- Size: M

### 3. 401이면 한 번만 갱신하고 같은 요청을 다시 보낸다
- Branch: token-refresh
- Depends on: 2
- Done when: IOS-13
- Tests: V6, V7, V18, V19, V8, V11, V12, V20
- Touches: iOS APIClient Auth(미들웨어, TokenRefresher)
- Risk: 인증, 동시성, 중복
- Size: M

### 4. 갱신이 안 되면 토큰을 지우고 로그아웃을 한 번 알린다
- Branch: refresh-logged-out
- Depends on: 3
- Done when: IOS-14
- Tests: V9, V10, V21
- Touches: iOS APIClient Auth(TokenRefresher, AuthEvent)
- Risk: 인증, 동시성
- Size: S

### 5. Apple 토큰으로 로그인하고 로그아웃한다
- Branch: login-logout
- Depends on: 4
- Done when: IOS-16
- Tests: V14, V15, V22, V17
- Touches: iOS APIClient Session, Auth(로그아웃 재전송 본문)
- Risk: 인증, 데이터노출
- Size: M

## App-only
- none (실제 서버와 Apple 로그인 창으로 확인하는 것은 S01 화면 폴더)

## Rejected
- 갱신을 미들웨어 밖 화면 모델에서: intent가 "화면은 신경 쓰지 않는다".
- 단위 3·4를 하나로: 갱신 실패 처리만 따로 확인할 수 있고, 한 층이 V 11개로 커진다.
- 키체인을 단위 5로: `TokenStore`가 처음 생기는 단위 2에 둬야 저장소 모양이 한 번에 정해진다.

## Deferred
- spec Deferred 그대로(서버 유예 시간, 앱 확장 동시 갱신, 화면 폴더 몫, 생성 코드 커밋 재검토).
