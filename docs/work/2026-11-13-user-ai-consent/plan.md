# Plan: 가입 동의 화면에 AI 처리 동의 더하기

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- 서버 `user`에 `AgreementService.confirm`(나이·약관·처리방침 세 칸 검사), `UserAgreement`(V4 `user_agreements`), `GET /me`의 `agreements`가 있다. 앱은 `AgreementView`(토글 하나, `linkRow` 둘)와 `AgreementModel`(`ageConfirmed`, `canStart`)이 있고, `AppModel`이 `me.agreements == config.agreements`로 분기한다.
- 진행 중인 PR: `2026-11-13-action-cost-guard`(#349~#351)가 `conventions.md` `/app-config` 예시의 다른 줄과 `application.yml`을 고친다. 마이그레이션은 없다.
- 먼저 머지: 고칠 머지된 테스트 `Auth04AgreementsTest`·`AgreementVersionChangeTest`·`Set05DeleteAccountTest`(본문에 맞는 `aiProcessingVersion`), `PeriodSourceTests`·`QA10SourceTests`·`RadiusColorRowSourceTests`(옛·새 동의 화면을 둘 다 받게) (폴더 없는 PR, /build가 연다)

## Shape
- 설정 `chaekmeokja.app.ai-processing-version: "2026-11-13"`, `AppVersionProperties.aiProcessingVersion`(`@NotBlank`)
- `V13__user_agreements_ai_processing.sql`: `user_agreements.ai_processing_version text` (비울 수 있음)
- `AgreementService.confirm(userPublicId, ageConfirmed, termsVersion, privacyVersion, aiProcessingVersion)`, `UserAgreement.record(userId, terms, privacy, ai, now)`
- `Agreements`·`MeResponse.Agreements`·`AppConfigResponse.Agreements`·`AgreementRequest`에 `aiProcessingVersion`
- iOS `APIClient.Agreements.aiProcessingVersion: String?`(`init(..., aiProcessingVersion: String? = nil)`), `AppConfigAPI`·`MeAPI.AgreementsBody`·`AgreementAPI` 본문
- iOS `AgreementModel`: `termsAgreed`, `privacyAgreed`, `aiAgreed`, `allAgreed`, `toggleAll()`. `AgreementView`는 체크 원 `Button` 다섯 줄과 "보기" 셋

## Verify
- 서버 전체: `cd server && ./gradlew test`. 단위 1: `./gradlew test --tests '*Auth05*' --tests '*Auth04*' --tests '*AgreementVersionChange*' --tests '*AppConfig*' --tests '*OpenApiExport*'`
- iOS 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`-derivedDataPath build/DerivedData`)
- 단위 2·3: 같은 테스트 명령에 `-only-testing:APIClientTests/<스위트>` 또는 `-only-testing:ChaekmeokjaTests/<스위트>`

## Units

### 1. 서버가 AI 처리 안내 버전을 주고 받아 남긴다
- Branch: ai-processing-version
- Depends on: none
- Done when: AUTH-05(`POST /me/agreements` 422, `GET /me`·`/app-config`의 버전)
- Tests: V1, V2, V3, V4, V5, V6, V7
- Touches: server user(api·application·domain), common(config·api), 마이그레이션, `application.yml`, `docs/common/conventions.md`·`data-model.md`·`openapi.yaml`, `docs/open-questions.md`
- Risk: 스키마변경, 계약
- Size: M

### 2. 앱이 AI 처리 안내 버전을 읽고 보내고, 다르면 동의 화면으로 간다
- Branch: ios-api-ai-version
- Depends on: 1
- Done when: AUTH-05(`/app-config`와 다르면 앱이 동의 화면을 띄운다)
- Tests: V12, V13, V15
- Touches: iOS APIClient Features(AppConfigAPI, MeAPI, AgreementAPI, `Agreements`), APIClient `openapi.yaml` 복사
- Risk: 계약
- Size: S

### 3. 동의 화면에서 네 항목을 각각 또는 모두 체크해야 시작한다
- Branch: agreement-four-checks
- Depends on: 2
- Done when: AUTH-04(바뀜), AUTH-05(AI 줄의 업체·보내는 것·목적, "보기")
- Tests: V8, V9, V10, V11, V14, V16, V17
- Touches: iOS 앱 Features(Agreement 뷰·화면 모델), `docs/common/screens.md`
- Risk: none
- Size: M

## App-only
- 라이트·다크·대비 증가·가장 큰 글자에서 AI 줄 설명이 잘리지 않고 시작하기와 겹치지 않음
- VoiceOver가 체크 줄을 "<항목>, 필수, 선택됨/선택 안 됨", "보기"를 "<항목> 보기"로 따로 읽음

## Rejected
- 서버와 APIClient를 한 단위로: 모듈 경계(서버·iOS)를 넘는 PR이 되고 OpenAPI 복사가 서버 생성물을 기다린다
- APIClient와 동의 화면을 한 단위로: V13·V15(시작 분기)는 화면 모델 없이 `Agreements` 칸만으로 처음 나온다

## Deferred
- spec Deferred와 같음(AI 줄 최종 문구, 처리방침 앵커, 심사 계정 SEO-78, 철회·JIT 동의)
