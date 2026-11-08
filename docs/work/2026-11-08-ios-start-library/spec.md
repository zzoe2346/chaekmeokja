# Spec: 앱 시작, 로그인, 서재 화면

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-api-client](../2026-11-08-ios-api-client/spec.md)
depends: none
roadmap: none
linear: SEO-47
screens: v2-UpdateRequired, v2-Login, v2-Agreement, v2-Main, v2-LibraryEmpty, v2-Loading, v2-Offline, v2-LoadError, v2-BookAdd, v2-BookAddDuplicate (캔버스 버전 1794114384-b0db)

## Design

API 계약은 바꾸지 않는다. 서버 코드도 바꾸지 않는다. 앱과 `APIClient` 패키지만 고친다.

### 앱 시작 분기

```
앱 열기 ─→ AppModel.start()
  1. GET /app-config ── 실패 → 기기에 둔 값 ── 없음 → .launchFailed(연결 없음, 다시 시도)
  2. 앱 버전 < minSupportedVersion → .updateRequired (S19, 여기서 멈춤)
  3. 저장한 토큰 없음 → .signIn (S01)
  4. GET /me ── APIError.loggedOut → .signIn
              ├ 연결 실패 → 기기에 둔 agreements가 지금 버전과 같으면 .main, 아니면 .launchFailed
              └ 성공 → agreements가 null이거나 버전이 다름 → .agreement, 같음 → .main
  .main = 탭 3개(서재, 문장, 해보기)
  어느 상태든 AuthEvent.loggedOut → .signIn, 서재 캐시와 둔 agreements를 지운다
```

- 로그인 성공 뒤에도 4로 간다. 첫 가입은 `agreements`가 `null`이라 약관 화면이 뜬다(`isNewUser`를 따로 보지 않는다).
- 약관 화면에서 `POST /me/agreements` 200 → `.main`. 422 → `/app-config`를 다시 받아 버전을 바꾸고 약관 화면에 남는다. 다시 보내지 않는다(사용자가 다시 누른다).

### 놓는 곳

```
ios/Chaekmeokja/
├── App/              ChaekmeokjaApp, AppModel(루트 상태, 시작 분기), RootView(상태별 화면)
└── Features/
    ├── Launch/       UpdateRequiredView(S19), LaunchFailedView
    ├── SignIn/       SignInView(S01), SignInModel, AppleSignIn(nonce, AuthenticationServices 감싸기)
    ├── Agreement/    AgreementView, AgreementModel
    ├── MainTabs/     MainTabView, 빈 탭(문장, 해보기)
    ├── Library/      LibraryView(S03), LibraryModel, LibraryCache, 칸별 뷰
    └── BookAdd/      BookAddSheet(S04), BookAddModel
ios/Packages/APIClient/Sources/APIClient/
├── Session/          login(apple:) 고침
└── Features/         AppConfigAPI, MeAPI, LibraryAPI, BooksAPI (프로토콜 + 생성 클라이언트로 만든 구현 + 앱 모델)
```

- 화면 모델은 `Features/`의 프로토콜만 받는다. 생성된 타입은 패키지 밖으로 내지 않는다(ADR 0030).
- `AppModel`은 `@MainActor @Observable`이고 환경(`.environment`)으로 내린다(ADR 0029). `APIService`, `AppConfigStore`, `LibraryCache`를 갖는다.

### 로그인 (AUTH-01)

- `APIService.login(appleIdentityToken:)`을 `login(apple: AppleCredential)`로 바꾼다. `AppleCredential`은 `identityToken`, `authorizationCode`, `nonce`(원래 값)를 갖고, 본문 `{ token, authorizationCode, nonce }`로 보낸다(`2026-10-30-auth` spec "로그인"). 반환값은 그대로 없다.
- `AppleSignIn`: 시도마다 32바이트 난수(`SecRandomCopyBytes`)로 nonce를 만들고, Apple 요청에는 그 SHA-256 16진수를 넣는다. 원래 값은 그 시도의 메모리에만 둔다.
- Apple 창은 `ASAuthorizationController`를 프로토콜(`AppleAuthorizing`)로 감싼다. 테스트는 가짜를 쓴다. 사용자가 취소하면(`ASAuthorizationError.canceled`) 오류 문구 없이 S01에 남는다. 그 밖의 실패(Apple 오류, 서버 4xx·5xx)는 버튼 위에 앱 고정 문구 "로그인하지 못했어요. 다시 해 주세요", 연결 실패는 "인터넷에 연결되어 있지 않아요"를 보인다.
- 앱 타깃에 Sign in with Apple 권한(entitlement)을 더한다.

### app-config (IOS-17)

- `AppConfigStore`: 받은 `/app-config`를 `UserDefaults`에 JSON으로 둔다. 비밀 값이 없다.
- 버전 비교: `CFBundleShortVersionString`과 `minSupportedVersion`을 `.`으로 나눠 숫자로 앞에서부터 비교한다. 빈 자리는 0(`1.2` = `1.2.0`). 서버 값을 숫자로 못 읽으면 막지 않는다.
- S19 버튼은 Info.plist `AppStoreURL`을 연다.
- 정책 값(`bookTitleMaxLength`, `bookAuthorMaxLength`)은 여기서 읽는다.

### 서재 (LIB-01)

`GET /library` 칸과 `v2-Main`의 짝:

| 칸 | 보이는 것 | 숨기는 때 |
| --- | --- | --- |
| `pending`, `pendingTotal` | "이어서 하기": 최근 2개, `type: review` → "되짚어 보기" + 칩 "N장 남음"(`remainingPhotoCount`), `type: action` → "해보기 고르기" + 칩 "제안 N개", 오른쪽 `endedAt` 상대 날짜, 아래 책 제목. 3개 이상이면 "N개 더 보기"(N = 받은 개수 − 2)로 펼친다 | `pending` 빔 |
| `readingBooks`, `readingBookTotal` | "읽고 있는 책" 카드 한 권마다: 제목, "문장 N개"(`highlightCount`). `readingBookTotal`이 받은 수보다 많으면 "읽는 책 N권 모두 보기" 줄 → `GET /books?status=reading`을 끝까지 넘겨 펼친다 | 0권이면 빈 서재 |
| `todayReview` | "오늘의 복습 문장": SentenceCard 서재 크기, 출처 "[책 제목] N쪽"(쪽수 없으면 제목만), 오른쪽 `savedAt` 상대 날짜 | `null` |
| `recentHighlights` | "최근에 먹은 문장": 줄마다 문장 | 빔 |
| `finishedBookCount` | 접힌 "다 읽은 책 N권". 펼치면 `GET /books?status=finished`(limit 20), 끝에 닿으면 `nextCursor`로 다음 쪽 | 0 |

- 빈 서재(`v2-LibraryEmpty`): `readingBookTotal`이 0. 다른 칸은 있으면 그 아래에 그린다.
- "독서 시작" 버튼은 S04 시트를 연다. ②가 책 고르기 시트로 바꾼다.
- 다른 폴더의 화면으로 가는 누르기(이어서 하기, 책 카드, 복습 문장, 최근 문장, 다 읽은 책 줄, 설정 버튼)는 이 폴더에서 붙이지 않는다. 설정 버튼은 ⑤가 더한다.
- 상태: 불러오는 중 → `v2-Loading` 뼈대. 연결 실패 + 캐시 있음 → 캐시 내용과 "인터넷에 연결되어 있지 않아요. 마지막으로 불러온 내용을 보여 드려요" 띠, 독서 시작 꺼짐과 "연결되면 독서를 시작할 수 있어요"(`v2-Offline`). 연결 실패 + 캐시 없음, 또는 서버 에러 → `v2-LoadError` 모양 "서재를 불러오지 못했어요" / "잠시 뒤에 다시 해 주세요" / "다시 해 보기".
- 다시 불러오기: 서재가 처음 보일 때, 당겨서 새로 고침, 앱이 앞으로 올 때, 책을 추가한 뒤.
- `LibraryCache`: 마지막 `GET /library` 응답을 사용자별 파일로 Application Support에 둔다. 파일 보호 `completeUntilFirstUserAuthentication`. 로그아웃과 `loggedOut`에 지운다.
- 상대 날짜: 같은 날 "오늘", 하루 전 "어제", 2~6일 전 "N일 전", 그 앞은 "M월 d일", 해가 다르면 "yyyy년 M월 d일". 사용자 기기 시간대로 날을 센다.

### 책 추가 (LIB-03)

- `v2-BookAdd` 시트. 제목, "저자 (선택)", "추가" 버튼, 닫기.
- "추가"는 앞뒤 공백을 지운 제목이 1자 이상이고 `bookTitleMaxLength` 이하, 저자가 `bookAuthorMaxLength` 이하일 때만 켜진다. 길이는 서버처럼 글자 수(Character)로 센다. 요청 중에는 꺼진다.
- 본문: 앞뒤 공백을 지운 `title`, 저자가 비면 `author`를 보내지 않는다.
- 201 → 시트를 닫고 서재를 다시 불러온다.
- 409 `BOOK_DUPLICATE` → 제목 아래 "이미 서재에 있는 책이에요"(`v2-BookAddDuplicate`), "추가" 꺼짐. 제목이나 저자를 고치면 문구가 사라지고 다시 켜진다. "그 책으로 독서 시작"은 ②가 더한다.
- 422 → 같은 자리에 서버 `message`. 연결 실패 → "인터넷에 연결되어 있지 않아요".

### 탭 (IOS-18)

- 표준 `TabView`, 순서 서재, 문장, 해보기. 아이콘은 SF Symbols. 처음 탭은 서재.
- 문장·해보기 탭은 `ContentUnavailableView`로 탭 이름과 "곧 볼 수 있어요"만 보인다. ④·⑤가 바꾼다.

### 같이 고칠 문서

- `ios/CLAUDE.md` "아직 정하지 않은 것": 로그인 공유 상태 줄을 지우고 "정한 것"에 `AppModel` 한 줄을 더한다.
- `docs/common/screens.md` 화면 이동 "앱 열기" 줄: 약관이 바뀐 사용자도 약관 화면으로 간다는 것을 더한다.

## Decisions

- 로그인 상태와 시작 분기는 앱 루트 `AppModel` 하나가 갖는다. `APIService.events`를 여기서만 듣고, `login`·`logout`은 여기서만 부른다. 하나가 도는 동안 다른 것은 무시한다(api-client report "`logout()` 중 `login()`"). 버린 것: 화면 모델마다 토큰 저장소를 보고 S01로 보내기(로그아웃 처리가 흩어짐) (위험: 인증)
- `/app-config`·`GET /me`를 받지 못하면 기기에 둔 값으로만 진행한다. 둔 값이 없으면 "연결 없음"과 다시 시도만 보인다. 최소 버전과 약관 확인을 건너뛰는 길이 없다. 버린 것: 받지 못하면 확인을 건너뛰고 서재로 (위험: 인증)
- `GET /me`가 연결 실패일 때 기기에 둔 `agreements`가 지금 버전과 같으면 서재로 간다. `v2-Offline`이 오프라인 서재를 보이고, 이미 확인한 사용자라 위 결정의 "건너뛰는 길"이 아니다. 둔 값은 `GET /me` 성공 때마다 바꾸고 로그아웃에 지운다.
- Apple nonce는 시도마다 새 32바이트 난수, 메모리에만 둔다. Apple에는 SHA-256 16진수, 서버에는 원래 값(서버 `AppleTokenVerifier` 규칙). (위험: 인증, 묻지 않음)
- `APIService.login(appleIdentityToken:)`을 `login(apple:)`로 바꾸고 api-client V14 테스트의 부르는 곳을 고친다. 지금 함수는 `authorizationCode`가 없어 서버가 늘 422를 준다. 옛 이름을 남기지 않는다.
- 로그인 뒤 약관 판단은 `isNewUser` 대신 `GET /me`의 `agreements`로 한다. 첫 가입과 약관이 바뀐 사용자를 한 길로 다룬다(user-settings spec "POST /me/agreements").
- 서재 캐시에는 문장 본문이 들어 있다. 사용자별 파일, 파일 보호 `completeUntilFirstUserAuthentication`, 로그아웃·`loggedOut`에 지운다. 로그에 쓰지 않는다. (위험: 데이터노출, 묻지 않음)
- 책 추가 버튼은 요청 중 꺼진다. 두 번 누르면 두 번째가 거짓 409를 받는다. (위험: 중복, 묻지 않음)
- 같은 책일 때는 `v2-BookAddDuplicate`대로 시트에 남아 문구를 보인다. intent 질문에서 "안내 후 시트 닫기"로 답했지만 시안은 시트 안 문구다(모양은 시안).
- `v2-Main`의 "지난번 132쪽"은 책 응답에 쪽수가 없어 그리지 않는다. "문장 N개"만 보인다. 시안을 고치자고 알린다(Deferred).
- 서재 "독서 시작"은 이 폴더에서 S04를 연다. 빈 서재 문구("독서 시작을 누르고 읽을 책을 추가해 보세요")와 맞고, ①만으로 책을 추가할 길이 생긴다.
- 읽는 책이 20권을 넘을 때의 "모두 보기"는 시안에 없어 SelectRow가 아닌 표준 목록 줄로 만든다.
- 기능 묶음 프로토콜(`LibraryAPI` 등)은 `APIClient` 패키지에 둔다. 가짜 전송으로 응답 변환을 패키지 테스트에서 본다.
- 기능 ID는 `IOS`를 이어 쓴다(IOS-16 다음). 서재·책 추가·로그인은 그 기능의 ID(LIB, AUTH)다(`work/README.md` "기능 ID").
- Dependencies: none (AuthenticationServices, CryptoKit은 시스템 프레임워크)

<!-- 읽음: screens.md 화면 표·이동·시안 지도, auth spec AUTH-01·02·04와 로그인 본문(token, authorizationCode, nonce), server AppleTokenVerifier·LoginRequest (nonce 검사), openapi.yaml LoginRequest, user-settings spec POST /me/agreements·app-config, conventions.md GET /app-config, book-library spec GET /library·POST /books·화면 동작, session-reading intent·spec·report Changes, 옛 session-capture spec SES-01 책 고르기(#168 직전), ios-foundation·ios-components·ios-api-client intent·spec·report, ios/CLAUDE.md, design-system.md 말투·화면 표기, risk.md, testing.md iOS 절, 앱 RootView·RootModel, APIService.login, 캔버스 보드 10장(버전 1794114384-b0db) -->

## Verify

- V1 (IOS-17) `minSupportedVersion` "1.2.0", 앱 "1.1.9" → `.updateRequired`, `GET /me` 0번 / 앱 "1.2.0" → `.updateRequired` 아님. 대조군: 앱 "1.10.0", 서버 "1.9.0" → 막지 않음(문자열 비교가 아님). 서버 "abc" → 막지 않음
- V2 (IOS-17) `/app-config` 연결 실패, 둔 값의 최소 버전이 앱보다 높음 → `.updateRequired` / 둔 값이 낮음 → 다음 단계로 감
- V3 (IOS-17) `/app-config` 연결 실패, 둔 값 없음 → `.launchFailed`, `GET /me` 0번. 다시 시도에 200 → 다음 단계로 감
- V4 (IOS-17) `/app-config` 200 → 새 `AppConfigStore` 인스턴스가 같은 `minSupportedVersion`·`agreements`·`bookTitleMaxLength`를 읽는다
- V5 (IOS-17) S19 버튼 → 연 주소가 Info.plist `AppStoreURL`과 같다
- V6 (AUTH-02) 토큰 저장됨, `GET /me`의 `agreements`가 `/app-config`와 같음 → `.main`, `GET /me` 1번, 로그인 0번. 대조군: 토큰 없음 → `.signIn`, `GET /me` 0번
- V7 (AUTH-01) 가짜 Apple이 identityToken·authorizationCode를 줌 → `POST /auth/apple/login` 본문 `token`·`authorizationCode`가 그 값, `nonce`가 그 시도에서 만든 원래 값. Apple 요청의 nonce는 원래 값의 SHA-256 16진수. 대조군: 두 번 시도 → 두 원래 값이 다르다
- V8 (AUTH-01) 로그인 200 뒤 `GET /me`의 `agreements` null → `.agreement` / 같은 버전 → `.main`
- V9 (AUTH-01) 가짜 Apple이 취소 → `.signIn`, 오류 문구 없음, 로그인 호출 0번. 대조군: 로그인 401 `PROVIDER_TOKEN_INVALID` → `.signIn`, 오류 문구 "로그인하지 못했어요. 다시 해 주세요", 저장한 토큰 없음
- V10 (AUTH-01) 로그인이 도는 동안 로그인을 한 번 더, 로그아웃을 한 번 부름 → 로그인 호출 1번, 로그아웃 호출 0번. 대조군: 끝난 뒤 다시 로그인 → 호출 합 2번
- V11 (AUTH-04) 토큰 저장됨, `GET /me`의 `termsVersion`이 `/app-config`와 다름 → `.agreement` / `privacyVersion`만 다름 → `.agreement` / 둘 다 같음 → `.main`
- V12 (AUTH-04) 약관 화면에서 나이 확인 전 → 시작하기 꺼짐. 확인 뒤 시작하기 → `POST /me/agreements` 본문 `ageConfirmed: true`, 두 버전이 `/app-config` 값, 200 → `.main`
- V13 (AUTH-04) `POST /me/agreements` 422 → `/app-config` 1번 더 받음, `.agreement`에 남음, `POST` 합 1번(저절로 다시 보내지 않음). 이어서 다시 받은 `/app-config`가 새 버전 "2026-12-01"을 줌 → 시작하기를 다시 누름 → 두 번째 `POST` 본문의 두 버전이 "2026-12-01", 200 → `.main`
- V14 (AUTH-04) 이용약관·개인정보 처리방침 줄 → 연 주소가 Info.plist `TermsURL`·`PrivacyURL`과 같다
- V15 (AUTH-02) `.main`에서 `AuthEvent.loggedOut` → `.signIn`, 서재 캐시 파일 없음, 둔 `agreements` 없음. 대조군: `.signIn`에서 같은 이벤트 → `.signIn` 그대로
- V16 (AUTH-02) 토큰 저장됨, `GET /me` 연결 실패, 둔 `agreements`가 지금 버전과 같음 → `.main` / 둔 값 없음 → `.launchFailed` / 둔 값이 옛 버전 → `.launchFailed`
- V17 (AUTH-02) 토큰 저장됨, `GET /me`가 `APIError.loggedOut` → `.signIn`
- V18 (IOS-18) `.main` → 탭 3개, 순서 서재·문장·해보기, 처음 고른 탭 서재
- V19 (LIB-01) `pending` 3개(`pendingTotal` 3), `readingBooks` 1권, `todayReview`, `recentHighlights` 2개, `finishedBookCount` 4 → 이어서 하기 2줄과 "1개 더 보기", 펼치면 3줄. 읽는 책 1장, 복습 문장, 최근 문장 2줄, "다 읽은 책 4권". 대조군: `pending` [], `todayReview` null, `recentHighlights` [], `finishedBookCount` 0 → 네 칸 모두 없음
- V20 (LIB-01) `pending` review `remainingPhotoCount` 1 → 칩 "1장 남음" / action `suggestionCount` 3 → 칩 "제안 3개". `todayReview.highlight.page` 132 → 출처 "[책 제목] 132쪽" / `page` null → "[책 제목]"
- V21 (LIB-01) 고정 시계 2026-11-08 10:00(Asia/Seoul)에서 상대 날짜: 같은 날 → "오늘", 11-07 → "어제", 11-05 → "3일 전", 11-01 → "11월 1일", 2025-12-31 → "2025년 12월 31일". 대조군: 2026-11-07T23:30+09:00(UTC로는 11-07 14:30)과 2026-11-07T00:30+09:00(UTC로는 11-06) → 둘 다 "어제"(기기 시간대로 센다)
- V22 (LIB-01) `readingBookTotal` 0 → 빈 서재. 대조군: `readingBookTotal` 0, `finishedBookCount` 2 → 빈 서재와 "다 읽은 책 2권"이 함께
- V23 (LIB-01) `readingBooks` 20권, `readingBookTotal` 25 → "읽는 책 25권 모두 보기", 누르면 `GET /books?status=reading`을 `nextCursor`가 null일 때까지 부르고 25권. 대조군: `readingBookTotal` 20 → 줄 없음, `GET /books` 0번
- V24 (LIB-01) 다 읽은 책 펼침 → `GET /books?status=finished&limit=20` 1번. 끝에 닿음, `nextCursor` "c1" → `cursor=c1`로 1번 더. 대조군: `nextCursor` null → 더 부르지 않음
- V25 (LIB-01) `GET /library` 연결 실패, 캐시 있음 → 캐시 내용과 연결 없음 띠, 독서 시작 꺼짐 / 캐시 없음 → 불러오지 못함 / 500 → 불러오지 못함. 다시 해 보기에 200 → 내용, 띠 없음
- V26 (LIB-01) `GET /library` 200 → 캐시 파일이 그 사용자 이름으로 생기고 파일 보호가 `completeUntilFirstUserAuthentication`. 대조군: 다른 사용자로 로그인 → 앞 사용자 캐시를 읽지 않는다
- V27 (LIB-01) 응답 전 → 불러오는 중 상태. 200 뒤 → 불러오는 중 아님
- V28 (LIB-03) 서재의 독서 시작 → 책 추가 시트가 뜬다
- V29 (LIB-03) 제목 "  [책 제목]  ", 저자 "" → `POST /books` 본문 `title` "[책 제목]", `author` 키 없음. 201 → 시트 닫힘, `GET /library` 1번 더
- V30 (LIB-03) 추가 버튼: 제목 "   " → 꺼짐 / `bookTitleMaxLength`(app-config 값 5로 둠) 5자 → 켜짐 / 6자 → 꺼짐 / 저자 6자 → 꺼짐. 대조군: 한글 5자와 이모지 하나 섞인 5자 → 켜짐(글자 수로 셈)
- V31 (LIB-03) 409 `BOOK_DUPLICATE` → "이미 서재에 있는 책이에요", 시트 그대로, 추가 꺼짐. 제목 한 글자 고침 → 문구 없음, 추가 켜짐
- V32 (LIB-03) 응답이 오기 전 추가를 두 번 누름 → `POST /books` 1번. 대조군: 첫 응답 409 뒤 제목을 고쳐 다시 누름 → `POST /books` 합 2번 / 첫 응답 연결 실패 뒤 그대로 다시 누름 → 합 2번
- V35 (LIB-01) 서재가 처음 보임 → `GET /library` 1번 / 당겨서 새로 고침 → 1번 더 / 앱이 앞으로 옴(`scenePhase` active) → 1번 더. 대조군: 다른 탭에 갔다가 서재 탭으로 돌아옴 → 더 부르지 않음
- V33 (LIB-03) 422 → 서버 `message`가 보임 / 연결 실패 → "인터넷에 연결되어 있지 않아요". 둘 다 시트 그대로
- V34 (IOS-17·AUTH-01·LIB-01) V7·V15·V25 시나리오 뒤 화면 모델 상태와 오류 값의 `String(describing:)` → 토큰, authorizationCode, nonce 원래 값을 포함하지 않는다

## Deferred

- `AppStoreURL`, `TermsURL`, `PrivacyURL`의 실제 주소: 앱 스토어 ID와 약관 페이지가 아직 없다. 빌드 설정에 자리 값을 두고 출시 전 채운다(`open-questions.md`에 더할 후보).
- 서재 화면에서 다른 화면으로 가는 누르기, 설정 버튼, 독서 시작의 책 고르기: ②(SEO-48), ④(SEO-49), ⑤(SEO-50)
- `v2-Main` "지난번 132쪽": 책 응답에 마지막 쪽수가 없다. 캔버스 보드에서 지우거나, 서버에 칸을 더하는 새 폴더가 필요하다
- 같은 책일 때 S15로 가기: ⑤
- Sign in with Apple 실제 창은 서명 팀이 있는 기기·시뮬레이터에서 사람이 확인한다. 테스트는 가짜 `AppleAuthorizing`으로 본다
- 기기 등록(`PUT /me/devices`)과 푸시 권한: ③(ACT-06)과 ④(S16)
