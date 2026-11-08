# Plan: 앱 시작, 로그인, 서재 화면

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- 앱은 빈 `RootView`·`RootModel`뿐이다. `APIClient`에 생성 클라이언트, 키체인 토큰, 401 갱신, `AuthEvent.loggedOut`, `login(appleIdentityToken:)`(본문에 `token`만)이 있다. `DesignSystem` 컴포넌트 7종이 있다.
- 진행 중인 관련 PR 없음(#172는 lessons 문서).

## Shape
- 앱: `AppModel`(`@MainActor @Observable`, `state: .launching/.updateRequired/.launchFailed/.signIn/.agreement/.main`, `start()`, `signIn()`, `handle(AuthEvent)`), `RootView`가 상태별 화면. `Features/Launch|SignIn|Agreement|MainTabs|Library|BookAdd`
- 패키지 `APIClient/Features/`: `AppConfigAPI`, `MeAPI`(me, confirmAgreements), `LibraryAPI`, `BooksAPI`(list, add) 프로토콜 + `APIService` 구현 + 앱 모델(`AppConfig`, `Me`, `Library`, `Book`, `BookPage`). 생성 타입은 패키지 밖으로 내지 않는다
- `APIService.login(apple: AppleCredential)`로 바꿈(옛 이름 지움)
- 기기 저장: `AppConfigStore`(UserDefaults JSON, 둔 agreements 포함), `LibraryCache`(사용자별 파일, Application Support, `completeUntilFirstUserAuthentication`)
- 바깥 열기·Apple 창·시계는 프로토콜로 받아 테스트에서 가짜를 쓴다(`URLOpening`, `AppleAuthorizing`, 날짜 계산의 `now`·`TimeZone`)
- Info.plist 키 `AppStoreURL`, `TermsURL`, `PrivacyURL`(자리 값), Sign in with Apple 권한

## Verify
- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`xcodebuild test … -testPlan Chaekmeokja`)
- 단위별: 같은 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>` 또는 `-only-testing:APIClientTests/<스위트>`

## Units

### 1. 앱을 열면 업데이트 안내, 로그인, 서재 탭 중 하나로 간다
- Branch: launch-gate
- Depends on: none
- Done when: IOS-17, AUTH-02(저장한 토큰으로 바로 서재, `GET /me` 실패 처리), IOS-18
- Tests: V1, V2, V3, V4, V5, V6, V11, V16, V17, V18
- Touches: 앱 App·Features(Launch, MainTabs), APIClient Features(AppConfigAPI, MeAPI), 앱 설정(Info.plist 키), `ios/CLAUDE.md`
- Risk: 인증
- Size: M

### 2. Apple로 로그인한다
- Branch: apple-sign-in
- Depends on: 1
- Done when: AUTH-01
- Tests: V7, V8, V9, V10
- Touches: 앱 Features(SignIn), App(AppModel 로그인 한 번만), APIClient Session(`login(apple:)`), 앱 권한 파일
- Risk: 인증
- Size: M

### 3. 처음 가입했거나 약관이 바뀐 사용자가 나이 확인과 약관을 거친다
- Branch: agreement
- Depends on: 2
- Done when: AUTH-04
- Tests: V12, V13, V14
- Touches: 앱 Features(Agreement), APIClient Features(MeAPI confirmAgreements), `docs/common/screens.md`
- Risk: 인증
- Size: S

### 4. 서재가 모든 칸과 불러오기 상태를 그린다
- Branch: library
- Depends on: 3
- Done when: LIB-01(칸, 빈 서재, 상태, 캐시, 다시 불러오기), AUTH-02(로그아웃 이벤트에 캐시·둔 agreements 지우기)
- Tests: V15, V19, V20, V21, V22, V25, V26, V27, V34, V35
- Touches: 앱 Features(Library), App(로그아웃 정리), APIClient Features(LibraryAPI)
- Risk: 데이터노출, 인증
- Size: M

### 5. 읽는 책 전부와 다 읽은 책을 펼쳐 본다
- Branch: library-book-lists
- Depends on: 4
- Done when: LIB-01(읽는 책 20권 넘음, 다 읽은 책 펼침)
- Tests: V23, V24
- Touches: 앱 Features(Library), APIClient Features(BooksAPI list)
- Risk: none
- Size: S

### 6. 제목과 저자를 넣어 책을 추가한다
- Branch: book-add
- Depends on: 5
- Done when: LIB-03
- Tests: V28, V29, V30, V31, V32, V33
- Touches: 앱 Features(BookAdd, Library), APIClient Features(BooksAPI add)
- Risk: 중복
- Size: M

## App-only
- 실제 Sign in with Apple 창(서명 팀이 있는 기기·시뮬레이터)
- 라이트·다크·대비 증가·큰 글자에서 화면이 시안처럼 보이는지

## Rejected
- API·화면을 층으로 자르기(패키지 기능 API만 먼저): 혼자 테스트할 사용자 동작이 없다
- 서재를 한 단위로: V가 12개라 리뷰가 커진다. 목록 펼침(V23, V24)은 따로 떨어진다

## Deferred
- spec Deferred 그대로(실제 URL 값, 다른 폴더의 이동, "지난번 132쪽", 실제 Apple 창, 기기 등록)
