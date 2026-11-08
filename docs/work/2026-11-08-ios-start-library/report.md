# Report: 앱 시작, 로그인, 서재 화면

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: Apple nonce는 시도마다 32바이트 난수, 메모리에만, Apple에는 SHA-256 16진수 (spec Decisions)
- design: 서재 캐시(문장 본문)를 사용자별 파일, `completeUntilFirstUserAuthentication`, 로그아웃에 지움 (spec Decisions)
- design: 외 1개는 spec Decisions(책 추가 버튼 요청 중 꺼짐)
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->
- launch-gate: `swift-openapi-generator`가 `anyOf: [$ref, null]` 속성(`MeResponse.agreements`, `LibraryResponse.todayReview`·`openSession`)을 생성 타입에서 소리 없이 뺀다. 그 응답은 `RawJSON.getJSON`으로 같은 인증 미들웨어를 거쳐 직접 읽는다. 서버 OpenAPI 내보내기(nullable 표기)를 고치는 폴더가 필요하다

## Assumptions
- slice: 있던 `SessionTestSupport`의 `login(appleIdentityToken:)` 호출은 단위 2의 `준비 고침` 커밋으로 `login(apple:)`로 바꾼다. 판정 줄이 없는 도우미라 `/ship` 검사 2가 NOTE로 본다 (테스트 커밋은 있던 줄을 지울 수 없음)
- slice: V15(로그아웃 이벤트에 캐시·둔 agreements 지우기)는 `LibraryCache`가 처음 생기는 단위 4에 둔다. 상태 바꾸기만은 단위 1부터 있다 (위험: 인증)
- slice: V34(비밀 값이 상태 문자열에 없음)는 V7·V15·V25가 모두 있는 단위 4에 둔다 (위험: 데이터노출)
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- launch-gate: `/app-config`가 연결 실패가 아닌 이유(500, 디코딩)로 실패해도 둔 값으로 진행한다. spec 그림의 "실패"를 모든 실패로 읽었다 (위험: 인증)
- launch-gate: `GET /me`가 `loggedOut`·연결 실패가 아닌 오류(500 등)면 `.launchFailed` (spec에 없음)
- launch-gate: S19에 있을 때 `AuthEvent.loggedOut`이 와도 S19에 남는다. spec "어느 상태든 .signIn"보다 S19 "여기서 멈춤"을 우선했다 (위험: 인증)
- launch-gate: API 기본 주소는 Info.plist `APIBaseURL`(빌드 설정 `API_BASE_URL` = conventions.md 기본 주소). `AppStoreURL`·`TermsURL`·`PrivacyURL`은 자리 값(spec Deferred)
- apple-sign-in: 원래 nonce는 32바이트 난수의 소문자 16진수(64자)다. spec은 바이트 수만 정했다 (위험: 인증)
- apple-sign-in: Apple 요청 범위는 이메일만(`requestedScopes = [.email]`). 이름은 쓰지 않는다
- apple-sign-in: `AppModel.signIn()`은 `.signIn` 상태에서만 돈다. 로그인 뒤 `/me`가 실패하면 문구 없이 시작 분기 결과(`.launchFailed` 등)로 간다
- agreement: 422면 다시 받은 뒤 "약관이 바뀌었어요. 확인하고 다시 시작하기를 눌러 주세요"를 보인다. 연결 실패는 "인터넷에 연결되어 있지 않아요", 그 밖은 "확인하지 못했어요. 다시 해 주세요". spec은 422 뒤 문구를 정하지 않았다
- library: 사용자 ID를 `UserDefaults`(`AppConfigStore`)에 둔다. 오프라인으로 열 때 그 사용자의 캐시를 찾는 데 쓴다. 서버의 불투명 ID라 비밀 값이 아니다
- library: 캐시는 `Application Support/LibraryCache/library-<userID>.json`, 기기 백업에서 뺀다. `GET /me` id가 둔 값과 다르면 캐시를 비운다
- library: 읽는 책 카드는 "문장 N개"만 보인다. 보드의 "지난번 132쪽"은 `/library` 응답에 없다
- library: "서재를 불러오지 못했어요"는 `v2-LoadError` 모양(문장 탭 보드)을 서재 문구로 쓴다
- library-book-lists: 쪽 크기 20은 `conventions.md` "페이지네이션" 기본값이라 설정이 아닌 상수로 둔다. 읽는 책 모두 보기는 `limit`을 넣지 않는다(서버 기본값)
- library-book-lists: 다 읽은 책 펼침은 표준 `DisclosureGroup`, 끝 닿음은 마지막 행의 `onAppear`
- book-add: 길이 상한은 `AppConfig`에서 넘긴다. 설정이 없으면(nil) 앱은 막지 않고 서버 422 문구를 보인다
- book-add: plan의 `BooksAPI`(list, add)를 `BooksAPI`(목록)와 `BookAddAPI`(추가) 둘로 나눴다. 목록 가짜가 추가를 몰라도 되게
- book-add: 그 밖의 실패 문구는 "추가하지 못했어요. 다시 해 주세요"

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->
- launch-gate: 패키지에 `RawJSON.swift`(`getJSON`)와 `APIService.live(baseURL:tokenStore:)`를 더했다. 앱이 `OpenAPIURLSession`을 직접 가져오지 않게 한다
- launch-gate: Info.plist 키는 `ios/Config/Info.plist`(동기화 폴더 밖)에 두고 `INFOPLIST_FILE`로 합친다
- apple-sign-in: 패키지에 `AuthAPI` 프로토콜(`login(apple:)`, `logout()`)을 두고 `APIService`가 따른다. `AppModel`의 새 init 인자(`authAPI`, `appleSignIn`)는 기본값이 있다(`NoAuthAPI`)
- apple-sign-in: 권한 파일은 `ios/Config/Chaekmeokja.entitlements`(`CODE_SIGN_ENTITLEMENTS`)
- agreement: 약관 확인은 `MeAPI`가 아닌 별도 프로토콜 `AgreementAPI`(`confirmAgreements(_:)`)다. `MeAPI`에 더하면 단위 1 가짜가 컴파일되지 않는다
- library: V26 테스트를 준비 고침 커밋으로 고쳤다. 시뮬레이터의 `attributesOfItem`은 `.protectionKey`를 비워 줘 `URLResourceValues`로 읽는다(판정 줄 그대로)
- library: `RawJSON` 날짜 디코딩을 `ISO8601DateFormatter`(소수초 있음, 없음)로 바꿨다. 서재 날짜에 소수초가 온다
- library: `RootView.LibraryPlaceholder`를 지우고 DEBUG 컴포넌트 보기 링크를 서재 툴바로 옮겼다
- library: "독서 시작" 버튼은 자리만 둔다. 동작은 book-add

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->
| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| `start()`가 겹쳐 불리면 늦게 끝난 쪽이 상태를 덮는다 | Medium | fixed | 도는 중이면 겹친 호출을 무시한다 | launch-gate |
| `GET /me`를 기다리는 동안 `loggedOut`이 오면 `start()`가 `.signIn`을 `.main`으로 덮는다 | Medium | fixed | 상태를 바꾸기 전에 저장한 토큰이 있는지 다시 본다 | launch-gate |
| `/app-config`·`/me`가 둘 다 실패하면 둔 설정의 낡은 약관 버전끼리 비교한다 | Medium | kept | 이미 확인한 사용자만 들어가고 다음 온라인 시작에서 바로잡힌다(spec Decisions 오프라인 서재) | launch-gate |
| 서버 오류로 실패해도 "인터넷에 연결되어 있지 않아요"를 보인다 | Low | kept | 다시 해 보기로 같은 길을 탄다. 문구만 다르다 | launch-gate |
| `AppStoreURL`이 잘못되면 S19 버튼이 아무것도 안 한다 | Low | kept | 자리 값은 spec Deferred, 출시 전 채운다 | launch-gate |
| `CFBundleShortVersionString`이 없으면 "0"으로 본다 | Low | kept | 빌드 설정이 늘 값을 넣는다 | launch-gate |
| `RootView`의 쓰지 않는 `RootModel` | Low | fixed | 지웠다 | launch-gate |
| `ASAuthorizationController`가 지역 변수라 해제되면 콜백이 오지 않아 로그인이 영영 안 끝난다 | Medium | fixed | 세션이 콜백까지 컨트롤러를 붙든다 | apple-sign-in |
| `AppleAuthorization`의 `description`이 토큰을 보인다 | Low | fixed | 가렸다 | apple-sign-in |
| 로그인 도중 `AuthEvent.loggedOut`이 오면 로그인이 이어진다 | Low | kept | 새 토큰으로 정상 로그인이 끝난다. 데이터 손상 없음 | apple-sign-in |
| 로그인 뒤 `/me` 실패에 오류 문구가 없다 | Low | kept | 시작 분기 화면(`.launchFailed`의 다시 해 보기)이 같은 길을 연다 | apple-sign-in |
| 422 뒤 `/app-config` 다시 받기가 실패하면 안내 없이 옛 버전으로 남는다 | Medium | fixed | 다시 받기 실패는 그 오류로 던져 문구를 보인다 | agreement |
| 422에 사용자 안내가 없다 | Medium | fixed | "약관이 바뀌었어요…" 문구 | agreement |
| `confirmAgreements` 가드가 조건이 안 맞으면 조용히 끝난다 | Low | kept | 약관 화면에서만 부른다 | agreement |
| `NoAgreementAPI` 기본값이 조용히 쓰일 수 있다 | Low | kept | 앱은 `service`를 넘긴다. 기본값은 테스트·미리 보기용 | agreement |
| 로그아웃 뒤 도착한 `GET /library` 응답이 캐시를 다시 만든다 | Medium | fixed | 저장 전에 아직 `.main`인지 본다 | library |
| `userID`가 없으면 사용자 구분 없는 캐시 하나를 모두가 쓴다 | Medium | fixed | 빈 ID는 캐시를 읽지도 쓰지도 않는다 | library |
| 사용자가 바뀌어도(강제 종료 등) 앞 사용자 캐시가 남는다 | Medium | fixed | `GET /me` id가 바뀌면 캐시를 비운다 | library |
| 첫 응답 전 탭 전환으로 `.task`가 취소되면 실패 화면에 머문다 | Medium | fixed | 취소는 실패로 보지 않고 다음에 보일 때 다시 부른다 | library |
| 겹친 불러오기에서 옛 응답이 새 응답을 덮는다 | Low | fixed | 불러오기 번호로 마지막 것만 반영 | library |
| 캐시 폴더가 기기 백업 대상 | Low | fixed | `isExcludedFromBackup` | library |
| 내용이 있을 때 새로 고침 500이면 표시 없이 이전 내용을 보인다 | Low | kept | V25는 처음 불러오기만 정한다 | library |
| 캐시 쓰기 실패를 삼킨다 | Low | kept | 캐시는 덤이고 다음 응답에 다시 쓴다 | library |
| `pendingTotal`을 쓰지 않는다 | Low | kept | spec이 받은 개수 − 2로 정함 | library |
| 같은 `nextCursor`가 계속 오면 요청이 끝없이 나간다 | Medium | fixed | 본 커서가 다시 오면 멈춘다 | library-book-lists |
| 읽는 책과 다 읽은 책이 불러오기 표시를 같이 써서 펼침이 버려진다 | Medium | fixed | 둘을 나눴다 | library-book-lists |
| 새로 고침 뒤 펼친 목록이 옛 값으로 남는다 | Medium | fixed | 새로 받으면 읽는 책 펼침을 지우고 다 읽은 책 첫 쪽을 다시 받는다 | library-book-lists |
| 책 목록 실패를 삼켜 표시도 다시 시도도 없다 | Medium | kept | V23·V24가 실패 동작을 정하지 않는다. 다시 펼치면 다시 부른다 | library-book-lists |
| 쪽 사이에 같은 책이 겹쳐 `ForEach` id가 겹친다 | Low | fixed | 이미 있는 id는 거른다 | library-book-lists |
| 다른 코드의 409도 중복 문구를 보인다 | Medium | fixed | `BOOK_DUPLICATE`만 잡는다 | book-add |
| 201 뒤 시트가 내려가기 전 다시 누르면 두 번 보낸다 | Medium | fixed | 끝난 뒤 추가를 끈다 | book-add |
| 연결 실패 뒤 서버가 이미 만들었으면 다시 누를 때 중복 문구가 뜬다 | Medium | kept | 데이터는 중복되지 않고 새로 고치면 보인다. "그 책으로 독서 시작"은 다음 폴더 | book-add |
| V28이 버튼과 `.sheet` 연결을 보지 않는다 | Medium | kept | 뷰 테스트 도구가 없다 | book-add |
| 빈 422 message면 문구가 없다 | Low | fixed | 일반 문구 | book-add |
| 상한이 nil이면 앱이 막지 않는다 | Low | kept | 정책 숫자를 박지 않는다. 서버가 422로 막는다 | book-add |

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- launch-gate: V18은 탭 모델만 본다. `MainTabView`가 탭 3개와 "곧 볼 수 있어요"를 그리는지는 보지 않는다
- launch-gate: V5는 `openAppStore()`만 본다. S19 버튼이 그것에 이어졌는지는 보지 않는다
- launch-gate: `ChaekmeokjaApp`이 `service.events`를 `appModel.handle`로 잇는 것
- launch-gate: `/me` 500 → `.launchFailed`. V6의 로그인 호출 수(로그인 API가 아직 없어 토큰이 그대로인지로 본다)
- apple-sign-in: 실제 `SystemAppleAuthorizer`(`ASAuthorizationController` 수명, 취소 매핑, `request.nonce`)와 권한 파일. plan App-only
- apple-sign-in: 연결 실패 문구 "인터넷에 연결되어 있지 않아요", 로그아웃 중 로그인 무시(반대 방향), nonce가 32바이트인지
- agreement: 422 뒤 다시 받기 실패, 오류 문구들, 시작하기 연타, `AgreementView`의 토글·버튼 연결
- library: 탭 전환 취소와 겹친 응답 처리
- library: `LibraryView` 렌더링과 `.refreshable`·`scenePhase` 연결(모델 값만 본다)
- library: 실제 기기의 파일 보호 값(시뮬레이터에서 `URLResourceValues`로 읽음)
- library: 오프라인 시작에서 저장한 userID로 캐시를 찾는 `AppModel`→`MainTabView` 연결
- library-book-lists: 뷰 연결(모두 보기 누르기, 펼침, 끝 닿음), 실패 경로, 새로 고침 뒤 다시 받기
- book-add: `BookAddView`와 `.sheet` 연결, 201 직후 다시 누름, 설정 상한 전달
