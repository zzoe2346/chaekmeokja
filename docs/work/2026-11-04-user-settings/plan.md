# Plan: 내 정보·설정·기기·계정 삭제와 가입 동의 기록

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `GET /me`(user 모듈)는 있지만, 가입할 때 `reviewTime`·`timeZone`을 채우지 않아 null이고 `agreements`도 늘 null이다. `users`에 설정 칸은 모두 있다(`V1`). `EmailMask`는 spec 규칙대로 되어 있다.
- 인증 필터는 JWT 서명·만료만 본다. auth에는 `UserTokenLock`과 `RefreshTokenRepository.revokeAllActive`가 있고, user → auth 호출은 `LinkedProviders` 인터페이스로 한다.
- 인수 테스트 지원 코드에 가짜 애플 해지(`/apple/auth/revoke`, `revokedAppleUsers`, 설정 `chaekmeokja.auth.apple.revoke-uri`)가 이미 있다. 열린 PR은 없다.

## Shape

- 새 표(단위마다 마이그레이션 하나): `devices`, `user_agreements`, `account_deletion_reasons`
- user
  - `UserRepository.findByPublicIdForUpdate`(행 잠금)
  - `User.changeSettings(...)`, `User.markDeleted(now)`
  - `Device`, `UserAgreement`, `AccountDeletionReason` 엔티티
- user가 공개하는 것
  - `UserAccounts`: 지운 계정은 찾지 않는다. `isActive(publicId)`를 더한다(auth 보안 설정이 쓴다)
  - `LinkedProviders`: `disconnect(userId)`를 더한다. 토큰을 폐기하고 공급자 연결을 지운 뒤, 암호화한 애플 토큰을 담은 record를 돌려준다. `revokeAtProviders(그 record)`도 더한다. auth가 구현한다
- auth
  - `RevokeReason.ACCOUNT_DELETED`
  - `AuthProperties.Apple.revokeUri`
  - `AppleTokenClient.revoke`
- common
  - `PolicyProperties`에 `defaultReviewTime`, `defaultTimeZone`, `reviewTimeStepMinutes`, `deletionReasonMaxLength`를 더한다
  - 앱 설정에 `termsVersion`, `privacyVersion`을 더한다
  - `AppConfigResponse`에 `agreements`와 새 `policies` 두 칸을 더한다

## Verify

- 전체: `cd server && ./gradlew test` (Docker 필요)
- 단위별: `./gradlew test --tests '<아래 테스트 클래스>'`, 그리고 `ModularityTest`, `ArchitectureRulesTest`, `AppConfigApiTest`

## Units

### 1. 알림 설정을 보고 바꾼다
- Depends on: none
- Done when: SET-01, SET-02, SET-03, ACT-06(칸만)
- Tests
  - `acceptance/settings`의 `Set01ReviewNotificationTest`
    - 가입 직후 `GET /me`: `21:00`·`Asia/Seoul`·false·false, `onboarding.notificationAsked` false
    - `PATCH /me/settings`: 칸 하나씩 보내면 200이고 본문이 `GET /me`와 같다. 나머지 칸은 그대로다
    - `reviewTime`: `00:00`·`23:30` 통과. `08:15`·`08:29`·`08:31`·`23:59`·`24:00`·`0830`·`null`은 422이고 그대로다
    - `timeZone`: `America/New_York` 통과, `Mars/Olympus` 422, `reviewTime`은 그대로다
    - 칸이 다른 PATCH 네 개를 동시에 × 10회, 모두 반영된다
    - 로그인 필요
  - `Set02HidePreviewTest`: 켜고 끄며, 다른 칸은 그대로다
  - `Set03AccountInfoTest`: `providers` `["apple"]`. `emailMasked`는 `reader…`→`re***`, `abc`→`ab***`, `ab`→`a***`, `a`→`a***`, 이메일 없음→`null`
  - `AppConfigApiTest`: `reviewTimeStepMinutes` 30
- Touches: user(api·application·domain), common(config·api), docs(`conventions.md` `/app-config`)
- Risk: 동시성
- Size: M

### 2. 이 기기의 푸시 토큰을 등록하고 해제한다
- Depends on: none
- Done when: RVW-01(등록만), SET-04
- Tests
  - `acceptance/settings`의 `Set04DeviceTest`
    - `PUT` 새로 204, 덮어쓰기 204
    - 422: UUID 아님, `platform` `android`, `pushToken` 빈 값
    - `DELETE` 204, 다시 해제 404, 등록 안 한 기기 404
    - A의 기기를 B가 해제하면 404, 그 뒤 A가 해제하면 204
    - A가 등록한 `deviceId`를 B가 등록하면 204, 그 뒤 A 해제 404, B 해제 204
    - 같은 `deviceId` PUT 다섯 개를 동시에 보내도 모두 204, 그 뒤 해제는 한 번만 204
    - 로그인 필요
- Touches: user(api·application·domain), 마이그레이션 `devices`, docs(`data-model.md` `DEVICES.platform`)
- Risk: 권한, 중복
- Size: M

### 3. 첫 가입 때 나이 확인과 약관 확인을 남긴다
- Depends on: none
- Done when: AUTH-04
- Tests
  - `acceptance/auth`의 `Auth04AgreementsTest`
    - 가입 직후 `agreements` null
    - 3분 5초 뒤 확인하면 200, `ageConfirmedAt`은 초 단위 UTC이고 `GET /me`와 같다
    - 422이고 여전히 null: `ageConfirmed` false·없음, 버전 없음, 설정과 다른 버전
    - 로그인 필요
  - `AppConfigApiTest`: `agreements` 두 버전이 설정과 같다
  - 설정 버전을 바꿔 다시 확인하면 새 기록이 보인다. 테스트 설정으로 버전을 바꾼 별도 컨텍스트에서 확인한다
- Touches: user(api·application·domain), common(config·api), 마이그레이션 `user_agreements`, docs(`conventions.md` `/app-config`)
- Risk: none
- Size: M

### 4. 계정을 지우면 바로 접근이 막히고, 다시 들어오면 새 계정이다
- Depends on: 2(기기를 함께 지운다)
- Done when: SET-05(애플 해지 빼고), P-DATA-01(즉시 차단)
- Tests
  - `acceptance/settings`의 `Set05DeleteAccountTest`
    - 202 뒤, 같은 기기와 다른 기기 모두: 액세스 토큰은 401 `UNAUTHORIZED`, 리프레시 토큰은 401 `REFRESH_TOKEN_INVALID`
    - 같은 애플로 다시 로그인하면 `isNewUser` true, 다른 id, 처음 값, `agreements` null
    - 지운 계정의 `deviceId`를 다른 계정이 등록한 뒤 해제하면 204(남아 있지 않았다)
    - `confirm` 없음·`delete`, `text` 201자, code `bored`는 422이고 `GET /me`는 200(그대로)
    - code 다섯 개와 `text` 200자는 202
    - `AppConfigApiTest`: `deletionReasonMaxLength` 200
    - 로그인 필요
  - `auth` 통합 테스트: 삭제와 같은 계정의 토큰 갱신을 동시에 × 10회 겹쳐 보내도, 202 뒤 살아 있는 리프레시 토큰이 없다. `TokenTheftRaceTest`와 같은 방식
- Touches
  - user(api·application·domain)
  - auth: `LinkedProviders` 구현(user → auth 경계를 넘는다), 보안 설정의 계정 확인(auth → user `UserAccounts`)
  - 마이그레이션 `account_deletion_reasons`
  - docs(`data-model.md` `revoked_reason`, `conventions.md` `/app-config`)
- Risk: 인증, 동시성, 부분실패, 데이터노출
- Size: M

### 5. 계정을 지우면 애플 토큰도 해지한다
- Depends on: 4
- Done when: SET-05(애플 해지, D01)
- Tests
  - `Set05DeleteAccountTest`에 더한다
    - 202 뒤 가짜 애플이 그 사용자의 해지 요청을 정확히 한 번 받는다(올바른 client_secret, `token_type_hint` refresh_token)
    - 가짜 애플이 해지에 500을 주면 그래도 202이고, 토큰은 막히고, 다시 로그인하면 새 계정이다
  - 지원 코드: `FakeProviders`에 해지 실패 모드를 더하고 `FakeProvidersTest`로 확인한다
- Touches: auth(infra 애플 클라이언트·설정), user(application, 커밋 뒤 호출 순서), 인수 테스트 지원 코드
- Risk: 외부호출, 데이터노출
- Size: S

## App-only

| ID | 무엇 |
| --- | --- |
| SET-01 | 30분 단위 시간 선택기(`reviewTimeStepMinutes`), 기기 알림 권한이 꺼졌을 때 설정 앱 안내 |
| SET-03 | 공급자 아이콘과 가린 이메일, 이메일이 없으면 공급자만 |
| SET-04 | 안 올라간 사진이 있으면 로그아웃을 막기, 로그아웃 때 기기 해제(404 무시) → `POST /auth/logout` → 토큰·사진 캐시 정리 |
| SET-05 | 두 번 확인, 사유 고르기(건너뛰기 가능)와 기타 한 줄(`deletionReasonMaxLength`) |
| SET-06 | 이용약관, 개인정보 처리방침, 문의하기 링크 |
| AUTH-04 | 첫 로그인 직후 한 화면에서 확인해야 서재로 간다. `agreements`가 null이거나 버전이 `/app-config`와 다르면 다시 띄운다 |

## Rejected

- 표만 만드는 단위(마이그레이션 셋을 한 PR로): 혼자 테스트할 동작이 없다
- 계정 삭제를 한 단위로: 막기·다시 가입과 애플 해지는 따로 확인되고, 합치면 위험 다섯 개가 한 PR에 몰린다
- 알림 설정과 기기를 한 단위로: 서로 기다리지 않고, 위험(동시성과 권한)이 다르다

## Deferred

- spec의 Deferred 전부: 애플 해지 재시도, 완전 삭제와 `AccountDeleted` 이벤트, `users` 행 삭제 시점, 법적 검토 항목, 여러 공급자 장면, 같은 계정 `DELETE /me` 동시 두 번
- 옛 폴더 정리는 마지막 층(단위 5)에서 한다. 구현 중에는 옛 대조표를 쓰고(spec "Verify"), 지금 지우면 intent·spec·ADR 목록(D01~D04)·`MeController`·`MeService` 주석의 링크가 끊긴다
  - `2026-10-30-settings`를 지우고, 가리키던 곳을 이 폴더로 바꾼다
  - `2026-10-30-auth`는 AUTH-01~03이 남아 두고, `work/README.md` 옛 형식 표의 auth 줄에 "AUTH-04는 `2026-11-04-user-settings`로 옮김"을 적는다
- spec과 다르게 가는 것(구현 때 그 층의 Changes에 적는다)
  - 마이그레이션을 단위마다 하나씩 둔다: `V3` devices(2), `V4` user_agreements(3), `V5` account_deletion_reasons(4). spec은 `V3__user_settings.sql` 하나다
  - `account-purge-within: 7d`는 읽는 코드가 생기는 모듈(session-capture)에서 설정에 넣는다

## Changes

- 2(기기): 마이그레이션을 spec의 `V3__user_settings.sql` 하나 대신 단위마다 하나로 나눴다(`V3__devices.sql`). 층마다 혼자 머지·되돌릴 수 있게(plan Deferred에 미리 적은 것)
- 3(가입 동의): 마이그레이션은 `V4__user_agreements.sql`(단위 2와 같은 이유)
- 4(계정 삭제): 마이그레이션은 `V5__account_deletion_reasons.sql`(단위 2와 같은 이유). `account-purge-within: 7d`는 설정에 넣지 않았다(읽는 코드가 생기는 session-capture에서 넣는다, plan Deferred)
- 4(계정 삭제): auth의 `LinkedProvidersQuery`를 `AuthLinkedProviders`로 이름을 바꿨다. 조회만 하던 구현이 토큰 폐기·연결 삭제도 하게 돼서
- 4(계정 삭제): DB에만 남는 결과(이메일·기기·공급자 연결 삭제, `account_deleted`, 익명 사유와 UTC 날짜)를 확인하는 통합 테스트 `AccountDeletionStorageTest`를 더했다. 인수 테스트로는 지운 계정을 볼 수 없어서
- 4(계정 삭제): 리뷰에서 나온 경합 두 개를 막았다. 로그인(이미 있는 계정)도 `UserTokenLock`을 잡고 계정이 살아 있는지 다시 본다(지워졌으면 새 트랜잭션에서 새 계정으로). 기기 등록·동의 기록은 사용자 행을 잠근다. 삭제와 겹치면 지운 계정에 리프레시 토큰·기기가 남았다(`AccountDeletionRaceTest`의 두 테스트가 1번째 판에서 재현)
- 5(애플 해지): 옛 `2026-10-30-settings` 폴더는 지우지 않았다. P-DATA-02(원본 사진 보관)·SET-06 정의가 그 spec에만 있고 library spec·ADR 0001·open-questions가 가리켜서. `work/README.md` 줄에 SET-01~05와 AUTH-04를 옮겼다고 적고, ADR 목록 D01~D04와 `MeController` 주석은 새 폴더를 가리키게 했다. intent·spec의 "근거·previous" 링크는 옛 폴더가 남아 그대로 둔다. 폴더 삭제는 library `/design` 때(사용자 결정)
