# Plan: 가입 동의 화면을 약관·처리방침 두 체크로 줄이기

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- 서버 `user` 모듈이 `POST /me/agreements`에서 `ageConfirmed`와 세 버전을 검사하고, `user_agreements`에 `age_confirmed_at`, `ai_processing_version`을 남긴다(V4, V13). 앱은 네 체크 화면과 세 버전 비교로 동의 화면을 띄운다.
- 열린 PR은 워커 폴더(#346, #347)뿐이고 이 폴더와 겹치지 않는다.
- 먼저 머지: 고칠 머지된 테스트 `Auth04AgreementsTest`, `Auth05AiProcessingAgreementTest`, `Auth05AiVersionChangeTest`, `AppVersionPropertiesAiProcessingTest`, `AgreementRows`, `AgreementVersionChangeTest`, iOS `AgreementFourChecksTests`, `AgreementFourChecksSourceTests`, `AgreementAIAnchorTests`, `AgreementAIAnchorSourceTests`, `AgreementTests`, `LaunchAIProcessingVersionTests`, `QA12SourceTests`, APIClient `AIProcessingVersionAPITests`, `AgreementAPITests`, `GeneratedClientTests`, `AuthHeaderTests`, `TokenRefreshTests` (폴더 없는 PR, /build가 연다)

## Shape

- 서버: `AgreementRequest(termsVersion, privacyVersion)`, `AgreementService.confirm(userPublicId, termsVersion, privacyVersion)`, `Agreements(agreedAt, termsVersion, privacyVersion)`, `MeResponse.Agreements`, `AppConfigResponse.Agreements`도 같은 칸. `UserAgreement.record(userId, termsVersion, privacyVersion, now)`, `agreedAt()`.
- 설정: `AppVersionProperties`에서 `aiProcessingVersion` 지움, `application.yml`의 `ai-processing-version` 지움.
- 데이터: `V15__user_agreements_two_checks.sql`(`RENAME COLUMN age_confirmed_at TO agreed_at`, `DROP COLUMN ai_processing_version`). 층 1의 엔티티는 `@Column(name = "age_confirmed_at")`로 옛 칼럼을 가리키고, 층 2가 칼럼과 이름표를 함께 바꾼다.
- iOS APIClient: `Agreements(termsVersion:privacyVersion:)`, `AgreementAPI` 본문 두 칸, `MeAPI.AgreementsBody`·`AppConfigAPI`에서 AI 칸 지움, 복사한 `openapi.yaml`.
- iOS 앱: `AgreementModel`의 `termsAgreed`, `privacyAgreed`, `allAgreed`, `toggleAll()`, `openTerms()`, `openPrivacy()`. `AppLinks.privacyAIURL` 지움.

## Verify

- 전체: `cd server && ./gradlew test`, `cd ios && rm -rf build/test.xcresult && timeout 1800 xcodebuild test -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -testPlan Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17' -resultBundlePath build/test.xcresult -skipPackagePluginValidation -derivedDataPath build/DerivedData`, `cd ios && swift format lint --strict --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages`
- 단위 1: `cd server && ./gradlew test --tests '*Auth04*' --tests '*AppVersionProperties*' --tests '*OpenApiExportTest' --tests '*AppConfigApiTest'`
- 단위 2: `cd server && ./gradlew test --tests '*Auth04*'`
- 단위 3·4: 위 iOS 테스트 명령(전체)

## Units

### 1. 서버가 약관·처리방침 두 버전만 받고 동의 시각을 agreedAt으로 답한다
- Branch: server-two-versions
- Depends on: none
- Done when: AUTH-04, AUTH-05
- Tests: V1, V2, V3, V4, V6, V7, V20, V21
- Touches: server `user`(api, application, domain), `common`(config, api), `application.yml`, `docs/common/openapi.yaml`, `docs/common/conventions.md`
- Risk: 계약, 동시성
- Size: M

### 2. 동의 기록 칼럼을 agreed_at 하나로 정리한다
- Branch: agreements-columns
- Depends on: 1
- Done when: AUTH-04
- Tests: V5
- Touches: server 마이그레이션, `user` domain, `docs/common/data-model.md`
- Risk: 스키마변경
- Size: S

### 3. 앱이 두 버전으로 확인을 보내고 두 버전으로 동의 화면을 고른다
- Branch: ios-api-two-versions
- Depends on: 2
- Done when: AUTH-04
- Tests: V12, V13, V15, V18
- Touches: ios APIClient 패키지(Features, `openapi.yaml`), 앱 App(시작 분기는 그대로)
- Risk: 계약
- Size: M

### 4. 동의 화면이 두 체크와 "모두 동의해요"만 보인다
- Branch: ios-agreement-two-checks
- Depends on: 3
- Done when: AUTH-04
- Tests: V8, V9, V10, V11, V14, V16, V17, V19
- Touches: ios 앱 Features/Agreement, App(`URLOpening`), `docs/common/screens.md`, `docs/open-questions.md`, `docs/dev/roadmap.md`
- Risk: none
- Size: M

## App-only

- 라이트·다크, 가장 큰 글자 크기에서 두 줄의 "필수" 열이 맞고 시작하기와 겹치지 않음(spec "화면 확인")
- VoiceOver로 체크 줄과 "보기"가 따로 읽힘

## Rejected

- 마이그레이션을 층 1에 함께 두기: 검사 5에 걸리는 층을 하나로 좁혀 사람이 그 PR만 보게 한다.
- 서버와 iOS를 한 층에: 혼자 테스트할 수 없고 PR이 커진다.

## Deferred

- spec Deferred 그대로(심사 결과, 처리방침 체크, 시행일, SEO-78)
