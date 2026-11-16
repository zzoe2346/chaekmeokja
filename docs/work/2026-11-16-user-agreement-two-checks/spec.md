# Spec: 가입 동의 화면을 약관·처리방침 두 체크로 줄이기 (AUTH-04, AUTH-05)

intent: [intent.md](intent.md) · previous: 2026-11-13-user-ai-consent (네 체크, AI 처리 버전), 2026-11-04-user-settings (`POST /me/agreements`, `user_agreements`), 2026-11-14-user-privacy-pages (AI 줄 "보기" → `PrivacyURL#ai`)
depends: none
roadmap: 1
linear: SEO-97
screens: `v2-Agreement` (캔버스 https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2, 버전 1794650168-8543). 이 보드에서 "만 14세 이상이에요"와 "AI 처리에 동의해요" 줄을 뺀 모양을 따른다

## Design

AUTH-04의 기록에서 나이 확인과 AI 처리 안내 버전을 뺀다. 남는 것은 약관 버전, 처리방침 버전, 동의 시각 셋이다. 서버는 다른 API를 막지 않는다(AUTH-04와 같음). 앱이 이 화면을 지나야 서재로 간다.

### 서버 설정

- `chaekmeokja.app.ai-processing-version`을 `application.yml`과 `AppVersionProperties`에서 지운다.
- `terms-version`, `privacy-version`은 그대로(`@NotBlank`, 앱에 줌).

### GET /app-config

```json
"agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
```

### POST /me/agreements

```json
// 요청
{ "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
// 200: GET /me의 agreements와 같은 모양
{ "agreedAt": "2026-11-16T09:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01" }
```

- 두 버전 중 하나가 없거나 서버 설정과 다르면 422 `VALIDATION_FAILED`, 틀린 칸만 `details.fields`에(문구는 지금과 같음). 아무것도 남기지 않는다.
- 본문에 `ageConfirmed`, `aiProcessingVersion`이 있어도 읽지 않는다. 값이 무엇이든 결과에 영향이 없다.
- `agreedAt`은 서버 시각을 초 단위로 자른 UTC. 덮어쓰지 않고 한 줄씩 쌓고, 사용자 행을 잠근다(지금과 같음).

### GET /me

- `agreements`는 `{ agreedAt, termsVersion, privacyVersion }` 또는 `null`. `ageConfirmedAt`, `aiProcessingVersion` 키는 없다.

### 데이터

- `V15__user_agreements_two_checks.sql`:
  - `ALTER TABLE user_agreements RENAME COLUMN age_confirmed_at TO agreed_at;`
  - `ALTER TABLE user_agreements DROP COLUMN ai_processing_version;`
- 옛 행의 `age_confirmed_at` 값이 `agreed_at`이 된다. 두 시각은 처음부터 같은 값(확인한 서버 시각)이었다.
- `UserAgreement.record(userId, termsVersion, privacyVersion, now)`, 필드 `agreedAt`.
- `user.application.Agreements(agreedAt, termsVersion, privacyVersion)`, `MeResponse.Agreements`, `AppConfigResponse.Agreements`가 같은 칸을 쓴다. `AgreementRequest(termsVersion, privacyVersion)`.
- `docs/common/openapi.yaml`은 `OpenApiExportTest`로 다시 만든다. `MeResponseAgreements`의 필수 칸은 `agreedAt`, `termsVersion`, `privacyVersion`.

### 이미 나간 앱

- App Store에 나간 앱은 없다(출시 전).
- TestFlight 옛 빌드는 깨지지 않는다.
  - 옛 빌드가 보내는 `ageConfirmed`, `aiProcessingVersion`은 서버가 읽지 않아 200이 된다.
  - 옛 빌드는 `/app-config`와 `GET /me`의 `aiProcessingVersion`을 둘 다 `nil`로 읽어 서로 같다. 약관·처리방침 버전이 같으면 `.main`.
  - 옛 빌드는 `GET /me`를 생성 클라이언트가 아닌 자체 `Decodable`(`MeAPI.AgreementsBody`)로 읽고, 이 타입에는 시각 칸이 없다.
- 옛 빌드는 여전히 네 체크를 보인다. 새 빌드를 깔면 두 체크가 된다.

### iOS: APIClient

- `Agreements`: `termsVersion`, `privacyVersion` 둘. `aiProcessingVersion`과 init 인자를 지운다.
- `AgreementAPI.confirmAgreements`: 본문 `{ termsVersion, privacyVersion }`. `ageConfirmed`를 보내지 않는다.
- `MeAPI.AgreementsBody`, `AppConfigAPI`: `aiProcessingVersion`을 읽지 않는다.
- 기기에 저장된 옛 확인 기록(`aiProcessingVersion` 키가 있는 JSON)은 합성 `Codable`이 모르는 키를 건너뛰어 읽힌다. 두 버전이 `/app-config`와 같으면 오프라인 앱 열기가 `.main`이 된다(`2026-11-13-user-ai-consent` V15의 `.launchFailed`와 반대).
- `ios/Packages/APIClient/Sources/APIClient/openapi.yaml`은 새 `docs/common/openapi.yaml`을 다시 복사한다.

### iOS: 동의 화면 (`v2-Agreement`)

위에서 아래로:

1. "시작하기 전에", "책먹자를 쓰려면 아래 내용에 동의해 주세요"(지금과 같음).
2. 카드 하나: "모두 동의해요"(지금과 같음).
3. 카드 하나, 줄 둘(사이에 `Divider()`):
   - "이용약관에 동의해요" · "필수" · "보기" → `openTerms()`
   - "개인정보 처리방침에 동의해요" · "필수" · "보기" → `openPrivacy()`
4. 아래 고정: 오류 문구, "시작하기"(두 항목이 모두 켜져야 켜짐).

- "만 14세 이상이에요" 줄, "AI 처리에 동의해요" 줄과 설명을 지운다.
- 두 줄 모두 "보기"가 있으므로 보기 자리 비움(`viewSlotPlaceholder`)을 지운다.
- 체크 줄과 "보기" 버튼의 모양, 크기, 접근성은 지금과 같다(`2026-11-13-user-ai-consent` "동의 화면").

### iOS: 화면 모델

- `AgreementModel`: `var termsAgreed`, `var privacyAgreed`(처음 `false`). `ageConfirmed`, `aiAgreed`, `openAIProcessing()`을 지운다.
- `allAgreed`: 둘이 모두 켜짐. `toggleAll()`: `allAgreed`면 둘을 끄고, 아니면(하나만 켜졌어도) 둘을 켠다.
- `canStart`, `start()`, 422 뒤 체크를 그대로 두는 것은 지금과 같다.
- `AppLinks.privacyAIURL`(`URLOpening.swift`)을 지운다. 다른 곳에서 쓰지 않는다.
- `AppModel`은 바꾸지 않는다. `me.agreements == config.agreements` 비교에 두 칸만 남는다.

### 되살리는 길 (App Store 5.1.2(i)로 거절되면)

1. `/design`으로 새 작업 폴더를 만든다. AUTH-05는 결번이므로 새 기능 ID를 쓴다.
2. 서버: `user_agreements`에 `ai_processing_version text` 칼럼을 다시 더하고, 설정 `ai-processing-version`, 요청 필수 칸, 422, 응답 칸을 `2026-11-13-user-ai-consent` spec "Design"대로 다시 만든다.
3. iOS: AI 처리 체크 줄(업체 이름, 보내는 것, 목적), "보기" → `PrivacyURL#ai`, 모델 칸, APIClient 칸을 같은 spec대로 다시 만든다.
4. 처리방침 3절 첫 문단 끝에 가입 화면의 AI 처리 동의 문장을 다시 넣는다.
5. 그때 이미 App Store에 앱이 나가 있으면, 옛 앱은 새 필수 칸을 보내지 않아 422가 된다. `minSupportedVersion`을 함께 올린다.

### 같이 고칠 문서

- `docs/legal/terms.md`, `docs/legal/privacy.md`: 이 설계 브랜치에서 고쳤다(Decisions).
- `docs/common/conventions.md`: API 표 `POST /me/agreements` 줄(약관·처리방침 버전 기록, AUTH-04), `/app-config` 예시의 `agreements`, 아래 설명 줄(AI 처리 안내 버전 문장을 지움).
- `docs/common/data-model.md`: `USER_AGREEMENTS`의 `age_confirmed_at` → `agreed_at`, `ai_processing_version` 지움, "계정"·"가입 동의" 설명 줄에 V15.
- `docs/common/screens.md`: 앱 열기 줄(63, "두 버전"), S01 → S03 줄(64), S01 설명(109, "약관 동의"), 시안 표 `v2-Agreement` 줄(137, 이 폴더).
- `docs/open-questions.md`: "App Store 5.1.2(i) 제3자 AI 명시 동의 없이 심사를 통과하나"를 더하고 이 spec "되살리는 길"을 가리킨다.
- `docs/dev/roadmap.md`: 서버 기능 표 `auth`(순서 1) 아래, AI 처리 동의 줄 다음에 이 폴더 줄.

## Decisions

<!-- 읽음: 2026-11-13-user-ai-consent spec·report, 2026-11-04-user-settings spec (AUTH-04 원본) -->
<!-- 읽음: server user 모듈(AgreementService, AgreementRequest, Agreements, UserAgreement, MeResponse), application.yml, V4·V13 마이그레이션 (바꿀 곳) -->
<!-- 읽음: ios AgreementModel, AppModel 시작 분기, APIClient Agreements·MeAPI (바꿀 곳) -->
<!-- 읽음: server·ios·APIClient의 동의 관련 테스트 (고칠 머지된 테스트 찾기) -->
<!-- 읽음: docs/legal terms·privacy, docs/common conventions·data-model·screens (같이 고칠 문서) -->
- 체크는 이용약관, 개인정보 처리방침 둘. 만 14세 확인은 처리 근거가 계약 이행(15조1항4호)이라 22조의2가 걸리지 않아 뺀다. AI 처리 체크는 법이 아니라 심사용이었고, 걸리면 되살린다. (사람과 정함 2026-11-16)
- "모두 동의해요"를 남긴다. 버린 것: 두 줄이라 지우기. (사람과 정함 2026-11-16)
- 약관·처리방침에서 14세 가입 제한 문장을 모두 지운다. 버린 것: 약관에만 남기기(확인하지 않는 규칙이 된다). (사람과 정함 2026-11-16)
- AI 처리 버전은 설정, 요청·응답 칸, 검사 코드, DB 칼럼까지 모두 지운다. 출시 전이라 지울 기록은 개발·TestFlight 계정뿐이고, 이 동의는 법적 처리 근거가 아니라 남길 가치가 없다. 되살릴 때 칼럼은 마이그레이션 한 줄이다. 버린 것: 꺼 두기(쓰지 않는 분기가 남음), 코드만 지우고 칼럼 남기기. (위험: 스키마변경, 계약)
- 나이 확인은 요청에서 지우고, 칼럼 `age_confirmed_at` → `agreed_at`, 응답 `ageConfirmedAt` → `agreedAt`으로 이름을 바꾼다. 실제 값은 처음부터 동의한 서버 시각이었다. 앱은 이 칸을 읽지 않는다. 버린 것: 이름 그대로 두고 뜻만 바꾸기. (위험: 스키마변경, 계약)
- 배포 중 몇 초 동안 옛 서버 코드가 바뀐 칼럼으로 쓰기·읽기에 실패할 수 있다. 출시 전이고 서버가 한 대라 받아들인다. 버린 것: 늘리기 → 옮기기 → 줄이기(마이그레이션 셋). (위험: 스키마변경)
- 요청에 남은 `ageConfirmed`, `aiProcessingVersion`은 422로 막지 않고 읽지 않는다. TestFlight 옛 빌드가 깨지지 않는다. Spring Boot의 Jackson 설정이 모르는 칸을 건너뛰는 것에 기댄다(V2 대조군이 본다). (위험: 계약, 묻지 않음)
- 화면에서만 빼고 앱이 보이지 않는 AI 버전을 몰래 보내는 방식은 쓰지 않는다. 동의하지 않은 사용자에게 동의 기록이 남는다.
- AUTH-05는 결번으로 둔다(`docs/CLAUDE.md` "ID"). 되살릴 때 새 ID를 쓴다.
- 처리방침 3절의 업체 표와 `<a id="ai"></a>` 앵커는 그대로 둔다. 지원 페이지와 약관이 `privacy#ai`를 가리킨다.
- `docs/legal/terms.md`, `docs/legal/privacy.md`는 이 설계 브랜치에서 고친다. 사람이 고친 글을 사이트 PR(zzoe2346/jeongseonghun.com#18)에 바로 반영하라고 했고, 원본은 이 저장소에만 둔다(`2026-11-14-user-privacy-pages` Decisions). 앱 화면이 바뀌기 전까지 처리방침 글과 앱이 잠깐 어긋나지만 출시 전이다. (사람과 정함 2026-11-16)
- 처리방침 "거부 방법과 결과"의 "동의하지 않으면 가입할 수 없습니다" → "거부하면 앱을 쓸 수 없습니다", "동의를 거두려면" → "처리를 멈추려면". 가입 화면에 AI 동의가 없다. (사람과 정함 2026-11-16)
- 캔버스 보드 `v2-Agreement`는 고치지 않는다. 두 줄을 빼는 일이라 spec 글로 충분하다. 버린 것: 새 시안 버전(같은 모양에서 줄만 빠짐).
- 같은 칸 이름 `agreedAt`을 생성 OpenAPI 타입에서 필수로 둔다. 머지된 APIClient 테스트 중 생성 클라이언트(`meMe()`)로 `ageConfirmedAt` 본문을 읽는 것은 본문에 `agreedAt`을 더해 고친다. 생성 타입은 모르는 키를 건너뛰므로 두 키를 함께 둔 본문은 main에서도 통과한다.
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/auth/Auth04AgreementsTest.java` "AUTH-04 가입 3분 5초 뒤 확인하면 → 200, ageConfirmedAt은 서버 시각(초 단위 UTC), 두 버전, GET /me의 agreements와 같다" (새 동작: V2, 응답 키 `agreedAt`)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/auth/Auth04AgreementsTest.java` "AUTH-04 ageConfirmed가 false면 …", "… 없으면 …", "… null이면 → 422 VALIDATION_FAILED, agreements는 여전히 null" 셋 (새 동작: V2 대조군, 지운다)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/auth/Auth05AiProcessingAgreementTest.java` 전체(AUTH-05 V1, V2, V3, V5, AUTH-04 V6, AUTH-05 V7) (새 동작: V1, V2, V5. 파일을 지우고 인증 줄은 V6이 본다)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/auth/Auth05AiVersionChangeTest.java` "AUTH-05 V4 …" (새 동작: V1, 지운다)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/common/config/AppVersionPropertiesAiProcessingTest.java` "AUTH-05 V1 ai-processing-version이 빈 값인 설정으로 … 기동 실패" (새 동작: V7, 지운다)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/auth/AgreementRows.java` (테스트 도우미). `age_confirmed_at`, `ai_processing_version`을 쓰는 INSERT·SELECT (새 동작: V5, 칼럼이 바뀜)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementFourChecksTests.swift` "AUTH-04 V8", "AUTH-04 V9", "AUTH-04 V10", "AUTH-05 V11", "AUTH-05 V14", "AUTH-05 V16" (새 동작: V8~V11, V14, V16)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementFourChecksSourceTests.swift` "AUTH-05 V17 AgreementView.swift 소스: …네 항목·AI 처리 설명 각 1번, \"필수\" 4번 …" (새 동작: V17)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementAIAnchorTests.swift` "AUTH-05 V1 openAIProcessing() → …", "AUTH-05 V2 PrivacyURL이 이미 조각을 가진 번들 …" (새 동작: V17 `privacyAIURL` 0번, 지운다)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementAIAnchorSourceTests.swift` "AUTH-05 V3 … viewButton(action: model.openAIProcessing) 1번 …" (새 동작: V17, 지운다)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementTests.swift` "AUTH-04 V12 약관 화면에서 나이 확인 전 → 시작하기 꺼짐 …", "AUTH-04 V13 POST /me/agreements 422 → …" (새 동작: V8, V11, V14)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/LaunchAIProcessingVersionTests.swift` "AUTH-05 V13 앱 열기: … aiProcessingVersion만 다름 → .agreement …", "AUTH-05 V15 오프라인 … 옛 형식 → .launchFailed …" (새 동작: V13, V15)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/QA12SourceTests.swift` "AUTH-04 QA12-01 … 대조군: 보기 접근성 이름 3개는 1번씩 그대로", "AUTH-04 QA12-03 … viewSlotPlaceholder … 2번, viewButton(action: model. 3번" (새 동작: V17, 보기 이름 둘, 보기 자리 비움 0번, `viewButton(action: model.` 2번)
- 고칠 머지된 테스트: `ios/Packages/APIClient/Tests/APIClientTests/AIProcessingVersionAPITests.swift` "AUTH-05 V12" 셋 (새 동작: V12, 지운다)
- 고칠 머지된 테스트: `ios/Packages/APIClient/Tests/APIClientTests/AgreementAPITests.swift` "AUTH-04 V12 APIService.confirmAgreements(_:) → POST /me/agreements 본문 ageConfirmed: true, …" (새 동작: V12)
- 고칠 머지된 테스트: `ios/Packages/APIClient/Tests/APIClientTests/GeneratedClientTests.swift` "IOS-11 V2 GET /me가 200과 사용자 JSON이면 meMe()가 …", `AuthHeaderTests.swift`, `TokenRefreshTests.swift`의 `meMe()` 본문 (새 동작: V18, 본문에 `agreedAt`을 더함)
- 고칠 테스트 아님: `Auth04AgreementsTest`의 약관·처리방침 버전 없음·다름 422 넷, `AgreementVersionChangeTest`, `Set05DeleteAccountTest`, `accountpurge/PurgeSetup`. 본문에 남은 `ageConfirmed`, `aiProcessingVersion`은 서버가 읽지 않아 결과가 같다
- 고칠 테스트 아님: `RadiusColorRowSourceTests` IOS-26 V13·V15. `AgreementView`의 `DSRadius.lg`가 남고, `linkRow`는 이미 없어 그 줄을 보지 않는다
- 고칠 테스트 아님: `MeAPITests`, `SecretLeakTests`. `APIService.me()`의 자체 `Decodable`이 시각 칸을 읽지 않는다
- Dependencies: none

## Verify

서버

- V1 (AUTH-04) `GET /app-config` → `agreements`의 키가 `termsVersion`, `privacyVersion` 둘뿐이고 `conventions.md` 예시와 같다(`aiProcessingVersion` 키 없음)
- V2 (AUTH-04) 가입 3분 5초 뒤 두 버전만 맞게 보냄 → 200, 응답 키가 `agreedAt`, `termsVersion`, `privacyVersion` 셋뿐, `agreedAt` "2026-11-02T00:03:05Z"(초 단위 UTC), `GET /me`의 `agreements`와 같다 / 대조군: 다른 사용자가 같은 두 버전에 `ageConfirmed` false와 `aiProcessingVersion` "2026-01-01"을 더해 보냄 → 역시 200, 응답 키는 같은 셋 / 대조군: TestFlight 옛 빌드 본문(`ageConfirmed` true, 두 버전, `aiProcessingVersion` "2026-11-13") → 200, 응답 키는 같은 셋
- V3 (AUTH-04) 약관 버전 없음, 처리방침 버전 없음, 약관 버전이 설정과 다름, 처리방침 버전이 설정과 다름 네 경우 → 모두 422 `VALIDATION_FAILED`, `details.fields`에 틀린 칸 하나만(`ageConfirmed`, `aiProcessingVersion` 없음), `GET /me`의 `agreements`는 null, 그 사용자의 `user_agreements` 행 0개
- V4 (AUTH-04) 약관 버전으로 이미 동의한 사용자, 설정 `terms-version`을 바꾼 서버 → 옛 버전 확인은 422 / 새 버전 확인은 200, `GET /me`의 `termsVersion`이 새 버전, 그 사용자의 행 2개
- V5 (AUTH-04) `user_agreements` 칼럼(`information_schema.columns`) → `agreed_at` 있음(`NOT NULL`), `age_confirmed_at`, `ai_processing_version` 없음 / 대조군: `terms_version`, `privacy_version`, `created_at`은 있음 / 빈 DB를 Flyway로 V14까지 올리고 행 하나(`age_confirmed_at` "2026-11-02T00:03:05Z", `ai_processing_version` "2026-11-13", 두 버전 "2026-10-01")를 넣은 뒤 끝까지 올림 → 그 행의 `agreed_at` "2026-11-02T00:03:05Z", 행 수 1, `terms_version`, `privacy_version` 값 그대로
- V6 (AUTH-04) 토큰 없음, 발급하지 않은 토큰으로 두 버전 확인 → 401 `UNAUTHORIZED` (지금도 맞음: 인증 설정 그대로)
- V7 (AUTH-04) `ai-processing-version` 키가 없는 설정으로 `AppVersionProperties`를 묶음 → 기동 성공 / 대조군: `terms-version`이 빈 값 → 검증 오류로 기동 실패
- V20 (AUTH-05) `/app-config`의 `agreements`, `POST /me/agreements` 200 응답, `GET /me`의 `agreements` 셋 모두 → `aiProcessingVersion` 키 없음, `docs/common/openapi.yaml`에 `aiProcessingVersion` 0번 / 대조군: `termsVersion`은 셋 모두에 있음
- V21 (AUTH-04) 같은 사용자가 같은 두 버전으로 `POST /me/agreements`를 동시에 2번(스레드 둘을 겹침) → 둘 다 200, 그 사용자의 `user_agreements` 행 2개, 두 행의 `agreed_at`은 고정 시계의 시각

iOS

- V8 (AUTH-04) 동의 화면 처음 → 두 체크와 `allAgreed` 모두 false, `canStart` false, 시작하기 → `POST /me/agreements` 0번, `.agreement`에 남음
- V9 (AUTH-04) 이용약관만 켬, 처리방침만 켬 → 둘 다 `allAgreed` false, `canStart` false / 둘 다 켬 → `allAgreed` true, `canStart` true
- V10 (AUTH-04) 모두 꺼짐에서 `toggleAll()` → 둘 다 켜짐 / 다시 `toggleAll()` → 둘 다 꺼짐 / 하나만 켜진 상태에서 `toggleAll()` → 둘 다 켜짐 / 둘 켠 뒤 `privacyAgreed`만 끔 → `allAgreed` false, `canStart` false
- V11 (AUTH-04) 둘을 켜고 시작하기 → `POST /me/agreements` 1번, 본문 키가 `termsVersion`, `privacyVersion` 둘뿐(`ageConfirmed`, `aiProcessingVersion` 없음), 값이 `/app-config` 값(서로 다르게 둔 가짜: "2026-10-01", "2026-10-02"), 200 → `.main`
- V12 (AUTH-04) `APIService.confirmAgreements(_:)` → 요청 본문 키 `termsVersion`, `privacyVersion` 둘뿐 / `GET /me` 본문 `agreements` `{agreedAt, termsVersion, privacyVersion}` → `me.agreements`의 두 버전이 본문 값 / `GET /app-config` 본문 → `config.agreements`의 두 버전 / 대조군: `ageConfirmedAt`, `aiProcessingVersion` 키가 있는 옛 본문 → 읽기 성공, 같은 두 버전 / 대조군: `APIService.me()`가 `agreedAt` 없이 `ageConfirmedAt`만 있는 옛 서버 본문 → 읽기 성공, 같은 두 버전(생성 클라이언트는 V18에서 실패)
- V13 (AUTH-04) 앱 열기: `GET /me`의 두 버전이 `/app-config`와 같음 → `.main` / 약관 버전만 다름 → `.agreement` / 처리방침 버전만 다름 → `.agreement` / `agreements` null → `.agreement`
- V14 (AUTH-04) `POST` 422 → `/app-config` 1번 더 받음, `.agreement`에 남음, 두 체크는 켜진 채, 자동 재전송 없음(POST 합 1번) / 다시 받은 약관 버전이 "2026-12-01" → 시작하기 → 두 번째 POST의 `termsVersion` "2026-12-01", 200 → `.main`
- V15 (AUTH-04) 오프라인 앱 열기(`GET /me` 연결 실패): 기기에 저장된 확인 기록이 `aiProcessingVersion` 키가 있는 옛 형식이고 두 버전은 `/app-config`와 같음 → `.main` / 대조군: 두 버전 중 하나가 다른 기록 → `.launchFailed`
- V16 (AUTH-04) 이용약관 "보기" → `TermsURL` / 처리방침 "보기" → `PrivacyURL`. 두 번 모두 두 체크 값은 바뀌지 않음
- V17 (AUTH-04) `AgreementView.swift` 소스(주석 줄 뺌): "책먹자를 쓰려면 아래 내용에 동의해 주세요", "모두 동의해요", "이용약관에 동의해요", "개인정보 처리방침에 동의해요" 각 1번, "필수" 2번, `.accessibilityLabel("이용약관 보기")`, `.accessibilityLabel("개인정보 처리방침 보기")` 각 1번, `viewButton(action: model.` 2번, `toggleAll()` 1번, `DSCheckMark(` 1번 / "만 14세", "AI 처리", "Anthropic", "Voyage", `openAIProcessing`, `viewSlotPlaceholder` 각 0번 / `AgreementModel.swift`에 `ageConfirmed`, `aiAgreed`, `openAIProcessing` 각 0번 / `URLOpening.swift`에 `privacyAIURL` 0번 / 대조군: `AgreementModel.swift`에 `func openTerms`, `func openPrivacy` 각 1번
- V18 (AUTH-04) 생성 클라이언트 `meMe()`가 `agreements` `{agreedAt, termsVersion, privacyVersion}` 본문 → `.ok`, 같은 두 버전 / 대조군: `agreedAt`이 빠진 본문 → 디코딩 에러

문서

- V19 (AUTH-04) `docs/legal/terms.md`, `docs/legal/privacy.md`에 "14세" 0번 / `privacy.md`에 "AI 처리에 동의해요" 0번, `<a id="ai"></a>` 1번, "거부하면 앱을 쓸 수 없습니다" 1번 / 대조군: `privacy.md`의 "### Anthropic", "### Voyage AI" 소절은 1번씩 그대로 (지금도 맞음: 이 설계 브랜치에서 고쳤다)

화면 확인(테스트 아님, report.md Not tested로)

- 라이트·다크, 가장 큰 글자 크기에서 두 줄의 "필수" 열이 맞고 시작하기와 겹치지 않는다.
- VoiceOver: 체크 줄은 "<항목>, 필수, 선택됨/선택 안 됨"으로, "보기"는 "<항목> 보기"로 따로 읽힌다.

## Deferred

- App Store 5.1.2(i) 심사 결과: 거절되면 "되살리는 길"로 새 폴더. `open-questions.md`에 더한다.
- 개인정보 처리방침 체크 빼기: 이번 범위 밖(intent).
- 처리방침과 약관의 시행일: 사이트에 올리는 날로 바꾼다(`2026-11-14-user-privacy-pages` Deferred).
- 심사 계정과 심사 메모: SEO-78.
- Verify 다시 보기의 V14 지적(422가 아닌 실패에서 `/app-config`를 다시 받지 않는 대조군): 받아들이지 않음. 이 폴더가 바꾸지 않는 동작이고, 오류 문구 분기는 `2026-11-08-ios-start-library`가 본다.
