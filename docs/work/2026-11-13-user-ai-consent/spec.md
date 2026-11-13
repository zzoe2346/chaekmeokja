# Spec: 가입 동의 화면에 AI 처리 동의 더하기 (AUTH-04, AUTH-05)

intent: [intent.md](intent.md) · previous: 2026-11-04-user-settings (AUTH-04 API), 2026-11-08-ios-start-library (동의 화면, 시작 분기)
depends: none
roadmap: 1
linear: SEO-84
screens: `v2-Agreement` (캔버스 https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2, 버전 1794559828-f609). 고른 안의 근거는 시안 캔버스 https://claude.ai/artifact/UuTHtKphUkk5Ebudv8Gt1L 보드 `Four.dc.html`(누르면 움직임)

## Design

AUTH-04의 세 칸(나이 확인, 약관 버전, 처리방침 버전)에 AI 처리 안내 버전 한 칸을 같은 방식으로 더한다. 서버는 다른 API를 막지 않는다(AUTH-04와 같음). 앱이 이 화면을 지나야 서재로 간다.

### 서버 설정

| 키 | 값 | 앱에 주나 |
| --- | --- | --- |
| `chaekmeokja.app.ai-processing-version` | `"2026-11-13"` | 예(`agreements.aiProcessingVersion`) |

- `AppVersionProperties`에 `@NotBlank String aiProcessingVersion`. 없으면 서버가 뜨지 않는다.
- 이 버전은 AI 처리 줄의 안내(업체, 보내는 것, 목적)를 바꿀 때 올린다. 처리방침 본문만 바뀌면 `privacy-version`을 올린다.

### GET /app-config

```json
"agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01", "aiProcessingVersion": "2026-11-13" }
```

### POST /me/agreements

```json
// 요청
{ "ageConfirmed": true, "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01", "aiProcessingVersion": "2026-11-13" }
// 200: GET /me의 agreements와 같은 모양
{ "ageConfirmedAt": "2026-11-13T09:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01", "aiProcessingVersion": "2026-11-13" }
```

- `aiProcessingVersion`이 없거나 서버 설정과 다르면 422 `VALIDATION_FAILED`, `details.fields.aiProcessingVersion` "AI 처리 안내가 바뀌었어요. 다시 확인해 주세요". 아무것도 남기지 않는다.
- 다른 칸의 규칙(422 조건과 문구, 초 단위 서버 시각, 덮어쓰지 않고 쌓기)은 그대로다(`2026-11-04-user-settings` spec).
- 칸 하나가 틀려도 틀린 칸만 `details.fields`에 담는다. 지금 `invalid` 맵에 하나 더한다.

### GET /me

- `agreements`에 `aiProcessingVersion`이 더해진다. 이 기능 전에 남긴 기록(칸이 빈 옛 행)이면 `null`.
- 앱은 `/app-config`와 다르면 동의 화면을 띄우므로, 옛 행만 있는 사용자는 다음에 앱을 열 때 화면을 다시 본다.

### 데이터

- `V13__user_agreements_ai_processing.sql`: `ALTER TABLE user_agreements ADD COLUMN ai_processing_version text;` 비울 수 있다(옛 행). 새 행은 서비스가 검증한 값만 들어간다.
- `UserAgreement.record(userId, termsVersion, privacyVersion, aiProcessingVersion, now)`.
- `user.application.Agreements`, `MeResponse.Agreements`, `AppConfigResponse.Agreements`에 `aiProcessingVersion`.

### 이미 나간 앱

- App Store에 나간 앱은 없다(출시 전). TestFlight의 옛 빌드는 `aiProcessingVersion` 없이 보내 422를 받고 "약관이 바뀌었어요" 문구에 머문다. 새 빌드를 깔면 풀린다.

### iOS: APIClient

- `Agreements`에 `public var aiProcessingVersion: String?`. `init(termsVersion:privacyVersion:aiProcessingVersion: String? = nil)`이라 지금 부르는 곳은 그대로 컴파일된다.
- `Codable`이 없는 키를 `nil`로 읽으므로, 기기에 저장된 옛 확인 기록(`AppConfigStore.saveConfirmedAgreements`)도 읽힌다. `nil`은 `/app-config`의 값과 달라 오프라인이면 `.launchFailed`, 온라인이면 동의 화면으로 간다.
- `AppConfigAPI`, `MeAPI.AgreementsBody`가 `aiProcessingVersion`을 읽는다. `AgreementAPI.confirmAgreements`가 본문에 `aiProcessingVersion: agreements.aiProcessingVersion`을 더한다.
- `ios/Packages/APIClient/Sources/APIClient/openapi.yaml`은 서버가 만든 `docs/common/openapi.yaml`을 다시 복사한다.

### iOS: 동의 화면 (`v2-Agreement`)

시안 순서대로, 위에서 아래로:

1. "시작하기 전에"(`.title.bold()`), "책먹자를 쓰려면 아래 내용에 동의해 주세요"(`DSColor.inkSecondary`).
2. 카드 하나: "모두 동의해요"(`.title3.weight(.semibold)`, 체크 원 조금 크게).
3. 카드 하나, 줄 넷(사이에 `Divider()`):
   - "만 14세 이상이에요" · "필수"
   - "이용약관에 동의해요" · "필수" · "보기" → `openTerms()`
   - "개인정보 처리방침에 동의해요" · "필수" · "보기" → `openPrivacy()`
   - "AI 처리에 동의해요"와 그 아래 "사진에서 뽑은 문장을 Anthropic과 Voyage AI로 보내 추천 문장, 연관 문장, 해보기를 만들어요"(`.subheadline`, `DSColor.inkSecondary`) · "필수" · "보기" → `openPrivacy()`
4. 아래 고정: 오류 문구(지금과 같음), "시작하기"(`dsPrimary`, 네 항목이 모두 켜져야 켜짐).

- 지금의 토글과 `linkRow`(화살표 줄), "사진과 문장의 국외 이전 포함", "시작하기를 누르면 위 약관과 처리방침을 확인한 것으로 봐요"는 지운다.
- 체크 줄 하나는 `Button` 하나(줄 전체가 눌림, 높이 52 이상). 켜짐은 `checkmark.circle.fill`, 꺼짐은 `circle`. 색은 시안을 DS 토큰으로 옮긴다. 켜짐 상태는 `.accessibilityAddTraits(.isSelected)`로 읽힌다.
- "보기"는 체크 버튼과 따로인 `Button`(44×44 이상). 눌러도 체크가 바뀌지 않는다. 접근성 이름은 "<항목> 보기"(예: "이용약관 보기").
- 카드 배경은 `DSColor.surface`, 모서리 `DSRadius.lg`(지금과 같음).

### iOS: 화면 모델

- `AgreementModel`: `var ageConfirmed`, `var termsAgreed`, `var privacyAgreed`, `var aiAgreed`(처음 모두 `false`).
- `var allAgreed: Bool` 넷이 모두 켜짐. `func toggleAll()`: `allAgreed`면 넷을 끄고, 아니면(일부만 켜졌어도) 넷을 켠다.
- `canStart`: `allAgreed && !isSubmitting`. `start()`는 지금처럼 `appModel.confirmAgreements()`를 부른다.
- 422 뒤 `/app-config`를 다시 받고 화면에 남을 때 체크는 그대로 둔다. 사용자가 시작하기를 한 번 더 누른다.
- `AppModel`은 바꾸지 않는다. 이미 `me.agreements == config.agreements`와 저장된 확인 기록으로 분기하고, `Agreements`에 칸이 더해져 비교에 함께 들어간다.

### 같이 고칠 문서

- `docs/common/conventions.md`: `/app-config` 예시의 `agreements`, 아래 설명 줄(AI 처리 안내 버전), API 표 `POST /me/agreements` 줄.
- `docs/common/data-model.md`: `USER_AGREEMENTS`에 `ai_processing_version`, "가입 동의" 줄에 V13.
- `docs/common/screens.md`: 앱 열기 줄(63), S01 설명(109, "나이 확인·약관·AI 처리 동의"), 시안 표 `v2-Agreement` 동작 기준을 이 폴더로.
- `docs/open-questions.md`: AUTH-04 국외 이전 동의 줄을 지운다(이 폴더에서 정함).
- `docs/common/openapi.yaml`: `OpenApiExportTest`로 다시 만든다.

## Decisions

<!-- 읽음: server user 모듈(AgreementService, AgreementRequest, Agreements, UserAgreement, MeResponse), common(AppConfigResponse, AppVersionProperties), application.yml, V4·V12 마이그레이션 (바꿀 곳) -->
<!-- 읽음: ios Agreement(View, Model), AppModel 시작 분기, APIClient AppConfigAPI·MeAPI·AgreementAPI (바꿀 곳) -->
<!-- 읽음: server·ios의 AUTH-04 테스트와 AgreementView 소스 검사 테스트 (고칠 머지된 테스트 찾기) -->
- 동의는 가입 때 필수 하나로 받는다. 동의하지 않으면 서재로 갈 수 없다. 버린 것: 첫 촬영 전에 묻기(JIT), 동의 없이 AI 없이 쓰기(출시 뒤 후보). (사람과 정함 2026-11-13)
- AI 처리는 처리방침과 따로 체크 하나. Apple 5.1.2(i)의 "명시적 허락"과 포럼 거절 사례(처리방침과 일반 동의만 둔 앱) 때문. 버린 것: 처리방침 줄에 AI 한 줄만 더하기(체크 3개). (사람과 정함 2026-11-13)
- "모두 동의해요"를 둔다. 네 항목이 모두 필수라 한 번에 켜는 길이 있어야 한다. (사람과 정함 2026-11-13)
- 화면에는 나라 이름("미국")과 철회 방법 줄을 두지 않는다. 국외 이전 고지와 철회 방법은 처리방침(SEO-76)에 둔다. (사람과 정함 2026-11-13)
- 국외 이전은 개인정보보호법 28조의8①3호(처리위탁, 처리방침 공개)로 한다. 따로 받는 국외 이전 동의(①1호)는 두지 않는다. (사람과 정함 2026-11-13)
- AI 처리 동의 기록은 새 테이블이 아니라 `user_agreements`의 칸 하나. 세 동의가 늘 한 번에 같이 남고, `GET /me`가 가장 최근 행 하나만 본다. 버린 것: 동의 종류별 행(`type`, `version`), 읽기와 비교가 바뀐다. (위험: 스키마변경, 묻지 않음)
- `aiProcessingVersion`은 요청에서 필수. 없으면 422. 옛 앱이 없어 깨질 사용자가 없다. 버린 것: 없으면 받아 주기(동의 없는 기록이 남는다). (위험: 계약, 묻지 않음)
- 서버·워커가 사용자마다 동의 기록을 보고 AI 호출을 막지 않는다. 동의 없이는 서재로 갈 수 없다. (사람과 정함 2026-11-13)
- AI 줄 "보기"는 개인정보 처리방침(`PrivacyURL`)을 연다. 위탁과 국외 이전 절이 거기 있다(SEO-76). 버린 것: 앱 안 자세히 보기 화면(같은 글이 두 곳에 생긴다).
- "보기"는 지금처럼 `URLOpening`(Safari)으로 연다. 버린 것: 앱 안 시트(`SFSafariViewController`), 설정 화면 링크까지 바뀌어 범위 밖. (사람과 정함 2026-11-13)
- 체크는 `Toggle`이 아니라 체크 원 `Button`. 네 줄과 "모두 동의해요"의 모양을 맞춘다(시안).
- 422 뒤 체크를 지우지 않는다. 지금도 버전이 바뀌면 다시 누르게만 한다(`2026-11-08-ios-start-library` V13).
- 문서끼리: AI 처리 줄 문구는 시안과 intent가 같다. 최종 글은 구현된 화면을 보고 사람이 정한다(intent Out of scope). 바뀌면 이 문구를 소스 검사(V17)와 함께 고친다.
- 같은 `conventions.md` `/app-config` 예시를 `2026-11-13-action-cost-guard`도 고친다(`maxRegenerations` 줄). 다른 줄이라 depends가 아니다.
- `AppConfigApiTest`는 응답의 `agreements`를 `conventions.md` 예시와 통째로 비교한다. 서버 칸과 문서 예시를 같은 층에서 고치면 테스트 파일은 바꾸지 않는다.
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/auth/Auth04AgreementsTest.java` "AUTH-04 가입 3분 5초 뒤 확인하면 → 200, ageConfirmedAt은 서버 시각(초 단위 UTC), 두 버전, GET /me의 agreements와 같다" (새 동작: V2)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/auth/Auth04AgreementsTest.java`의 422 테스트 7개(ageConfirmed false·없음·null, 약관·처리방침 버전 없음·다름). 본문에 `aiProcessingVersion`이 없어 원래 이유가 아니어도 422가 된다. 맞는 AI 버전을 넣어 제 이유로만 실패하게 한다 (새 동작: V3, V6)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/user/AgreementVersionChangeTest.java` "AUTH-04 약관 버전이 바뀐 뒤 → 옛 버전 확인은 422 VALIDATION_FAILED, 새 버전으로 확인하면 GET /me가 새 기록을 보여 준다" (새 동작: V2, V4)
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/settings/Set05DeleteAccountTest.java` "SET-05 지운 뒤 같은 애플로 다시 로그인하면 → isNewUser true, 다른 id, 설정은 처음 값, agreements null" (새 동작: V2, 준비 단계의 확인이 200이어야 함)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementTests.swift` "AUTH-04 V12 약관 화면에서 나이 확인 전 → 시작하기 꺼짐. …" (새 동작: V8, V11)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementTests.swift` "AUTH-04 V13 POST /me/agreements 422 → /app-config 1번 더 받음, …" (새 동작: V14)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/PeriodSourceTests.swift` "IOS-17 V20 뷰 문구 전문: … AgreementView 2줄 …" (새 동작: V17)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/QA10SourceTests.swift` "SET-01 QA10-08 토글은 강조색 → SettingsView.swift, AgreementView.swift에 .tint(DSColor.brand) 1번씩. …" (새 동작: V17, AgreementView에 토글 없음)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/RadiusColorRowSourceTests.swift` "IOS-26 V15 두 줄 행 → … / linkRow 본문 .font(.subheadline) 1번 …" (새 동작: V17, `linkRow`를 지움. AI 줄 설명이 `.subheadline`)
- 고칠 테스트 아님: `ios/ChaekmeokjaTests/AgreementTests.swift` "AUTH-04 V14 이용약관·개인정보 처리방침 줄 → …". 모델의 `openTerms()`·`openPrivacy()`만 부르고, 둘은 이름과 동작이 그대로다
- 고칠 테스트 아님: APIClient 패키지 테스트(`AgreementAPITests`, `MeAPITests`, `AppConfigAPITests`, `GeneratedClientTests`). 본문을 키마다 보고, 새 칸은 `= nil` 기본값이 있다
- OpenAPI: 서버 코드에서 지금 방식대로 만든다. `MeResponseAgreements.aiProcessingVersion`은 null 가능(옛 행). `AgreementRequest`의 새 칸은 생성 타입에서 선택 칸이라 `= nil` 기본값으로 지금 호출이 컴파일된다. `/app-config`와 `GET /me`의 `agreements`는 생성 타입이 아니라 APIClient의 자체 `Decodable`(`AppConfigAPI` 본문, `MeAPI.AgreementsBody`)로 읽으므로 필수 여부가 앱 컴파일을 깨지 않는다
- Dependencies: none

## Verify

서버

- V1 (AUTH-05) `GET /app-config` → `agreements.aiProcessingVersion` "2026-11-13", `agreements`가 `conventions.md` 예시와 같다 / `ai-processing-version`이 빈 값인 설정으로 `AppVersionProperties`를 묶으면 → 검증 오류로 기동 실패. 대조군: 값이 있으면 기동
- V2 (AUTH-05) 가입 직후 네 칸 모두 맞게 확인 → 200, 응답 `aiProcessingVersion` "2026-11-13", `GET /me`의 `agreements`와 같다(`ageConfirmedAt` 초 단위 UTC 포함) / 대조군: 같은 사용자가 `aiProcessingVersion` 없이 세 칸만 보냄 → 422 `VALIDATION_FAILED`, `details.fields`에 `aiProcessingVersion`만, `GET /me`의 `agreements`는 null
- V3 (AUTH-05) 나이·약관·처리방침은 맞고 `aiProcessingVersion`만 "2026-10-01" → 422 `VALIDATION_FAILED`, `details.fields.aiProcessingVersion` "AI 처리 안내가 바뀌었어요. 다시 확인해 주세요", 다른 칸은 `details.fields`에 없음, `user_agreements` 행 0개 / `aiProcessingVersion`이 null → 같은 422
- V4 (AUTH-05) "2026-11-13"으로 이미 동의한 사용자, 설정 `ai-processing-version`을 "2026-12-01"로 바꾼 서버에서 "2026-11-13"으로 확인 → 422 / "2026-12-01"로 확인 → 200, `GET /me`의 `aiProcessingVersion` "2026-12-01", 그 사용자의 `user_agreements` 행 2개, 첫 행의 `ai_processing_version`은 "2026-11-13" 그대로(덮어쓰지 않음)
- V5 (AUTH-05) 이 기능 전 기록(`ai_processing_version`이 빈 행)만 있는 사용자 → `GET /me`의 `agreements`에 `aiProcessingVersion` 키가 있고 null, `termsVersion`·`privacyVersion`·`ageConfirmedAt`은 그 행의 값 / 그 뒤 네 칸으로 다시 확인 → `GET /me`의 `aiProcessingVersion` "2026-11-13", `ageConfirmedAt`이 옛 행의 값보다 뒤
- V6 (AUTH-04) 세 버전이 모두 맞고 `ageConfirmed`가 false → 422 `VALIDATION_FAILED`, `details.fields`에 `ageConfirmed`만, `agreements`는 null (지금도 맞음: 나이 검사는 그대로)
- V7 (AUTH-05) 토큰 없음·발급하지 않은 토큰으로 네 칸 확인 → 401 `UNAUTHORIZED` (지금도 맞음: 인증 설정 그대로)

iOS

- V8 (AUTH-04) 동의 화면 처음 → 네 체크와 `allAgreed` 모두 false, `canStart` false, 시작하기 → `POST /me/agreements` 0번, `.agreement`에 남음
- V9 (AUTH-04) 네 항목 중 하나씩만 빼고 셋을 켠 네 경우 → 모두 `allAgreed` false, `canStart` false / 넷을 켬 → `allAgreed` true, `canStart` true
- V10 (AUTH-04) 모두 꺼짐에서 `toggleAll()` → 넷 다 켜짐 / 다시 `toggleAll()` → 넷 다 꺼짐 / 둘만 켜진 상태에서 `toggleAll()` → 넷 다 켜짐 / 넷 켠 뒤 `aiAgreed`만 끔 → `allAgreed` false, `canStart` false
- V11 (AUTH-05) 넷을 켜고 시작하기 → `POST /me/agreements` 1번, 본문 `ageConfirmed` true와 세 버전이 `/app-config` 값(세 값을 서로 다르게 둔 가짜: "2026-10-01", "2026-10-02", "2026-11-13"), 200 → `.main`
- V12 (AUTH-05) `APIService.confirmAgreements(_:)`에 AI 버전 "2026-11-13" → 요청 본문 `aiProcessingVersion` "2026-11-13", `termsVersion`·`privacyVersion`·`ageConfirmed` true도 그대로 / `GET /me` 본문 `agreements.aiProcessingVersion` "2026-11-13" → `me.agreements?.aiProcessingVersion == "2026-11-13"`, 값이 null → nil / `GET /app-config` 본문 "2026-11-13" → `config.agreements.aiProcessingVersion == "2026-11-13"` / 대조군: 키가 없는 옛 본문(지금 `MeAPITests`·`AppConfigAPITests`의 본문) → 읽기 성공, nil
- V13 (AUTH-05) 앱 열기: `GET /me`의 `agreements`에서 `aiProcessingVersion`만 `/app-config`와 다름 → `.agreement` / null → `.agreement` / 세 버전 모두 같음 → `.main`
- V14 (AUTH-05) `POST` 422 → `/app-config` 1번 더 받음, `.agreement`에 남음, 네 체크는 켜진 채, 자동 재전송 없음(POST 합 1번) / 다시 받은 값의 AI 버전이 "2026-12-01" → 시작하기 → 두 번째 POST의 `aiProcessingVersion` "2026-12-01", 200 → `.main`
- V15 (AUTH-05) 오프라인 앱 열기(`GET /me` 연결 실패): 기기에 저장된 확인 기록이 AI 버전 없는 옛 형식(JSON에 키 없음) → 읽기에 실패하지 않고 `.launchFailed` / 세 버전이 모두 같은 기록 → `.main`
- V16 (AUTH-05) 이용약관 "보기" → `TermsURL` / 처리방침 "보기" → `PrivacyURL` / AI 처리 "보기" → `PrivacyURL`. 세 번 모두 네 체크 값은 바뀌지 않음
- V17 (AUTH-04, AUTH-05) `AgreementView.swift` 소스: "책먹자를 쓰려면 아래 내용에 동의해 주세요", "모두 동의해요", "만 14세 이상이에요", "이용약관에 동의해요", "개인정보 처리방침에 동의해요", "AI 처리에 동의해요", "사진에서 뽑은 문장을 Anthropic과 Voyage AI로 보내 추천 문장, 연관 문장, 해보기를 만들어요" 각 1번, "필수" 4번 / "확인한 것으로 봐요", "국외 이전 포함", `Toggle(`, `func linkRow`, "·" 각 0번 / `.accessibilityAddTraits(.isSelected)` 1번 이상 / `.accessibilityLabel("이용약관 보기")`, `.accessibilityLabel("개인정보 처리방침 보기")`, `.accessibilityLabel("AI 처리 보기")` 각 1번 / `toggleAll()` 1번(모두 동의해요 줄), `model.allAgreed`를 읽는 곳 1번 이상 / 대조군: `SettingsView.swift`에는 `Toggle(` 1번 이상

화면 확인(테스트 아님, report.md Not tested로)

- 라이트·다크·대비 증가, 가장 큰 글자 크기에서 AI 줄 설명이 잘리지 않고 시작하기와 겹치지 않는다(`design-system.md` "확인 체크리스트"). 넘치면 카드 영역이 스크롤된다
- VoiceOver: 체크 줄은 "<항목>, 필수, 선택됨/선택 안 됨"으로, "보기"는 "<항목> 보기"로 따로 읽힌다

## Deferred

- AI 처리 줄 문구의 최종 글: 구현된 화면을 보고 사람이 정한다. 바꾸면 V17 문구와 캔버스 보드를 함께 고친다
- "보기"가 처리방침의 위탁·국외 이전 절로 바로 가는 앵커: 처리방침 본문(SEO-76)이 생긴 뒤
- 심사 계정에 동의 기록이 없게 두어 심사관이 동의 화면을 보게 하기와 심사 메모: SEO-78
- 동의 철회 화면, 동의 없이 AI 없이 쓰는 길, 첫 촬영 전에 묻는 방식: 출시 뒤 후보
