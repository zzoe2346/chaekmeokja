# Spec: 내 문장, 문장 상세, 복습 카드 화면

intent: [intent.md](intent.md) · previous: [2026-11-08-ios-start-library](../2026-11-08-ios-start-library/spec.md)
depends: 2026-11-08-ios-start-library (`AppModel`·`MainTabView`·`LibraryView`·`BooksAPI`·`AppConfigStore`·상대 날짜를 만든다. 문장 탭 빈 자리를 이 폴더가 바꾼다)
roadmap: none
linear: SEO-49
screens: v2-MySentences, v2-MySentencesA, v2-MySentencesEmpty, v2-HighlightDetail, v2-AIFix, v2-HighlightMenu, v2-HighlightDelete, v2-HighlightEdit, v2-ReviewCard, v2-LoadError (캔버스 버전 1794114384-b0db)

## Design

API 계약과 서버 코드는 바꾸지 않는다. 앱과 `APIClient` 패키지만 고친다. 동작 기준은 [`highlight-my-sentences`](../2026-11-05-highlight-my-sentences/spec.md)(MY-01~05), [`reminder-daily-review`](../2026-11-06-reminder-daily-review/spec.md)(RVW-01·03·04, 푸시 본문), [`user-settings`](../2026-11-04-user-settings/spec.md)(`PUT /me/devices`), [`photo-capture`](../2026-11-05-photo-capture/spec.md)(`PATCH /photos/{id}`), [`review-look-back`](../2026-11-05-review-look-back/spec.md)(`GET /photos/{id}/image`).

### 놓는 곳

①의 뼈대를 따른다.

```
ios/Chaekmeokja/
├── App/              AppDelegate(새로, 푸시 받기), AppModel(탭 선택·복습 카드 경로·문장 바뀜 알림 더함)
└── Features/
    ├── MySentences/  MySentencesView(S12), MySentencesModel, BookFilterSheet
    ├── HighlightDetail/  HighlightDetailView(S13), HighlightDetailModel, HighlightEditSheet, AIFixSheet, PhotoViewer, TextDiff
    ├── ReviewCard/   ReviewCardView(S16), ReviewCardModel
    ├── Push/         PushRegistrar, DeviceIdentity, 시스템 감싸기 프로토콜
    ├── Library/      (①) 오늘의 복습·최근 문장 누르기만 더함
    └── MainTabs/     (①) 문장 탭 빈 자리를 MySentencesView로
ios/Packages/APIClient/Sources/APIClient/Features/
    HighlightsAPI, PhotosAPI, DevicesAPI (프로토콜 + 생성 클라이언트 구현 + 앱 모델)
```

- 화면 모델은 `Features/`의 프로토콜만 받는다. 생성된 타입은 패키지 밖으로 내지 않는다(ADR 0030).
- `HighlightsAPI`: `list(bookId:query:cursor:)`, `detail(id:)`, `similar(id:)`, `edit(id:text:method:)`, `delete(id:)`, `aiCorrection(id:)`.
- `PhotosAPI`: `imageURL(photoId:)`(`url`, `expiresAt`), `changePageNumber(photoId:page:)`(`Int?`).
- `DevicesAPI`: `register(deviceId:pushToken:appVersion:)`. `platform`은 늘 `"ios"`.
- 책 목록은 ①의 `BooksAPI`를 `status` 없이 부른다.
- ①의 app-config 앱 모델과 `AppConfigStore`에 `highlightEditMaxLength`를 더한다(`conventions.md` "앱 설정"에 이미 있다).

### 이동

```
문장 탭 NavigationStack: S12 ──문장──▶ S13 ──연관 문장──▶ S13 …
서재 탭 NavigationStack: S03 ──최근에 먹은 문장──▶ S13
                         S03 ──오늘의 복습 문장──▶ S16
푸시 누르기 ──▶ AppModel.openReviewCard ──▶ S16 (fullScreenCover, 안에 NavigationStack)
S16 ──연관 문장──▶ S13 (카드 안 스택)   S16 ──확인, 닫기──▶ 카드 닫힘, 서재 탭
```

- 탭 선택은 `AppModel.selectedTab`이 갖는다. ①이 `MainTabView` 안 `@State`로 두었으면 올린다.
- 복습 카드는 `AppModel.reviewCard: ReviewCardRoute?`(`highlightId`, `reviewId`는 있으면)로 `MainTabView`가 띄운다. 이미 떠 있으면 새 경로로 바꾼다.
- S13 → 해보기 상세(S18)는 이 폴더에서 붙이지 않는다(⑤).

### 문장이 바뀐 것 알리기

- `AppModel`이 `HighlightChange`(`.edited(id, text, page)`, `.deleted(id)`)를 내보낸다. S13이 고치기·쪽수·지우기에 성공하면 보낸다.
- S12 모델은 받은 것으로 목록의 그 줄을 고치거나 뺀다. 다시 부르지 않는다.
- 서재 모델은 받으면 `GET /library`를 한 번 다시 부른다(최근 문장·오늘의 복습이 바뀔 수 있다).

### S12 내 문장 (MY-01·02)

- 처음 보일 때 `GET /highlights`(커서 없음)와 `GET /books`(상태 없음, `nextCursor`가 null일 때까지)를 함께 부른다. `limit`은 보내지 않는다(서버 기본 20).
- 줄(`v2-MySentences`): 문장 최대 4줄(`SentenceText`), 아래 왼쪽 "[책 제목], 132쪽"(쪽수 없으면 제목만, `book`이 null이면 줄 없음), 오른쪽 `savedAt` 상대 날짜(①의 규칙). 누르면 S13.
- 머리 줄: 왼쪽 "최근에 남긴 순, N개", 오른쪽 책 칩. N은 모든 책이면 책 목록 `highlightCount`의 합, 한 책이면 그 책의 `highlightCount`. 검색 중에는 "검색 결과"만 쓴다. 책 목록을 못 받았으면 개수를 빼고 "최근에 남긴 순"만.
- 다음 쪽: 마지막 줄이 보이면 `nextCursor`로 부른다. 한 번에 하나만 부르고 `nextCursor`가 null이면 그친다. 실패하면 목록을 두고 끝에 "더 불러오지 못했어요" 줄과 "다시 해 보기".
- 당겨서 새로 고침: 지금 조건(책, 검색어)으로 첫 쪽부터 다시.
- 첫 쪽부터 다시 부를 때(검색어, 책 바꾸기, 새로 고침)마다 앞 요청을 취소하고, 늦게 온 앞 응답은 버린다.
- 검색(MY-02): 검색 칸 자리표시 "문장, 책 제목, 저자 검색". 입력이 멈추고 0.3초 뒤 `q`로 첫 쪽부터 부른다. 앞뒤 공백을 지우고 비면 `q`를 보내지 않는다. 새 입력이 오면 앞 요청을 취소하고, 늦게 온 앞 응답은 버린다. 길이는 앱이 막지 않는다. 422면 검색 칸 아래 서버 `message`.
- 책 고르기 시트(`v2-MySentencesA`, "책으로 보기"): 맨 위 "모든 책"과 합 개수, 그 아래 "최근 읽은 순"으로 `highlightCount`가 1 이상인 책만 `GET /books` 순서대로, 오른쪽 "N개". "책 제목 찾기" 칸은 받은 목록을 제목으로 거른다(대소문자 무시 부분 일치, 서버를 부르지 않음). 고르면 시트가 닫히고 칩이 책 제목이 되며 `bookId`로 첫 쪽부터. 고른 책이 404면 모든 책으로 돌아가 다시 부른다.
- 빈 상태:
  - 모든 책, 검색어 없음, 첫 쪽이 빔 → `v2-MySentencesEmpty` "아직 남긴 문장이 없어요" / "독서를 하며 표시한 쪽을 찍으면 여기에 모여요"
  - 검색 결과가 빔 → "찾는 문장이 없어요" / "다른 낱말로 찾아 보세요"
  - 한 책, 검색어 없음, 빔 → "이 책에 남긴 문장이 없어요"
- 불러오지 못함(첫 쪽이 연결 실패·서버 에러): `v2-LoadError` "문장을 불러오지 못했어요" / "잠시 뒤에 다시 해 주세요" / "다시 해 보기". 캐시는 두지 않는다.

### S13 문장 상세 (MY-03·04·05)

- 들어올 때 `GET /highlights/{id}`와 `/similar`를 함께 부른다. 상세가 404면 "지운 문장이에요" 빈 상태와 뒤로만. 그 밖의 실패는 `v2-LoadError` 모양 "문장을 불러오지 못했어요". `similar`만 실패하면 연관 영역을 숨긴다.
- 문장(`v2-HighlightDetail`): `SentenceStyle` 길이 규칙의 "문장 상세" 열, 자르지 않는다. 아래 "AI로 고치기"(테두리), "직접 고치기"(보조) 버튼.
- 책 줄: 왼쪽 원본 사진 작은 그림, 제목, "132쪽, 10월 24일에 먹음"(쪽수 없으면 "10월 24일에 먹음", 해가 다르면 "2025년 10월 24일에 먹음"), 오른쪽 "원본". 누르면 사진 보기(전체 화면, 두 손가락 확대, 닫기). `photoId`가 null이면 그림과 "원본"이 없고 누를 수 없다.
- 해보기: `actions`가 있으면 "이 문장에서 나온 해보기" 칸에 `content`를 줄마다. `status: done`이면 앞에 체크 표시. 누를 수 없다(⑤). 비면 칸이 없다.
- 연관 있는 문장(MY-04): `items` 최대 3개를 순서대로. 출처는 `bookId`가 이 문장 책과 같으면 "같은 책, 171쪽", 다르면 "[bookTitle], 171쪽"(쪽수 없으면 앞쪽만). 누르면 그 문장의 S13을 스택에 쌓는다. 비면 영역이 없다.
- 더 보기 메뉴(`v2-HighlightMenu`): "쪽수 고치기"(`photoId`가 null이면 없음), "문장 지우기"(빨강).

#### 원본 사진

- `GET /photos/{photoId}/image`로 서명 주소를 받고, 인증 헤더를 붙이지 않는 별도 `URLSession`(`ephemeral`, 디스크 캐시 없음)으로 받는다.
- 받은 그림은 `AppModel`이 가진 메모리 캐시(`NSCache`, 키 `photoId`)에만 둔다. 로그아웃·`loggedOut`에 비운다. 파일로 쓰지 않는다. (위험: 데이터노출)
- 서명 주소는 그림을 받을 때만 쓰고 두지 않는다. 받기 전 `expiresAt`이 지났으면 주소를 다시 받는다.
- 실패(409 `INVALID_STATE`, 연결 실패, 저장소 에러): 작은 그림은 회색 자리, 사진 보기는 "사진을 불러오지 못했어요"와 "다시 해 보기".

#### 직접 고치기 (`v2-HighlightEdit`)

- 시트 "직접 고치기", 지금 글이 든 여러 줄 입력, 아래 "처음 읽은 글자는 따로 남아요", "저장".
- "저장"은 앞뒤 공백을 지운 글이 1자 이상, `highlightEditMaxLength`(app-config) 글자 수(Character) 이하, 지금 글과 다를 때만 켜진다. 요청 중에는 꺼진다.
- `PATCH { editedText, editMethod: "manual" }`. 200 → 응답으로 상세를 바꾸고 시트를 닫고 `.edited`를 보낸다. 422 → 입력 아래 서버 `message`. 연결 실패 → "인터넷에 연결되어 있지 않아요". 시트 그대로.

#### AI로 고치기 (`v2-AIFix`)

- 버튼을 누르면 시트가 뜨고 "고치는 중이에요"를 보이며 `POST /highlights/{id}/ai-correction`을 한 번 부른다. 도는 동안 버튼은 다시 눌리지 않는다.
- `changed: true` → "AI로 고친 결과" 시트: "지금"(지운 글자에 취소선), "고친 뒤"(더한 글자 강조)와 칩 "N곳 바뀜", 안내 "적용한 뒤에도 직접 다시 고칠 수 있어요. 원문은 따로 보관해요.", "취소"·"적용".
- "적용" → `PATCH { editedText: suggestedText, editMethod: "ai" }`. 결과 처리는 직접 고치기와 같다. "취소" → 시트만 닫는다(저장 없음).
- `changed: false` → "고칠 곳을 찾지 못했어요"와 "닫기".
- 429 `RATE_LIMITED` → "오늘은 AI로 고치기를 다 썼어요. 내일 다시 해 주세요". 503 `AI_CORRECTION_UNAVAILABLE` → "지금은 AI로 고칠 수 없어요. 잠시 뒤에 다시 해 주세요". 연결 실패 → "인터넷에 연결되어 있지 않아요". 모두 "닫기"만.
- 바뀐 곳(`TextDiff`): 두 글을 글자(Character) 배열로 보고 가장 긴 공통 부분열로 맞춘다. 맞는 글자 사이에서 바뀐 한 덩어리(지움, 더함, 둘 다)가 "1곳"이다.

#### 쪽수 고치기

- 알림창 "쪽수 고치기", 숫자 입력(지금 쪽수가 들어 있음), "취소"·"저장". 비우고 저장하면 쪽수를 지운다(`null`).
- `PATCH /photos/{photoId} { pageNumber }`. 범위 검사는 서버가 한다. 200 → 상세의 쪽수를 응답 `pageNumber`로 바꾸고 `.edited`를 보낸다. 422 → 서버 `message`를 알림으로. 409 → "지금은 쪽수를 고칠 수 없어요".

#### 지우기 (`v2-HighlightDelete`)

- 확인 알림 "이 문장을 지울까요?" / "목록과 검색에서 빠져요. 이 문장에서 나온 해보기는 남고, 출처는 지운 문장으로 보여요." / "취소"·"지우기".
- `DELETE`. 204 또는 404 → `.deleted`를 보내고 S13을 닫는다. 그 밖 → "지우지 못했어요" 알림, 화면 그대로. 요청 중 "지우기"는 꺼진다.

### S16 복습 카드 (RVW-03·04)

- `ReviewCardRoute.highlightId`로 `GET /highlights/{id}`와 `/similar`를 함께 부른다. 서재의 `todayReview` 값을 미리 그리지 않는다(한 길).
- 모양(`v2-ReviewCard`): 머리 "오늘의 복습", 오른쪽 닫기. 문장은 큰따옴표로 감싸 `SentenceStyle` "복습 카드" 열, 자르지 않고 길면 스크롤. 출처 두 줄 "[책 제목] 132쪽" / 먹은 날(아래).
- 먹은 날: ①의 상대 날짜에서 "오늘" → "오늘 먹음", "어제" → "어제 먹음", "N일 전" → "N일 전에 먹음", 날짜 → "11월 1일에 먹음", "2025년 12월 31일에 먹음".
- 연관 있는 문장: `items`의 첫 하나만. 비거나 `similar`가 실패하면 영역이 없다. 누르면 카드 안 스택에 S13.
- "확인"과 닫기: 카드를 닫고 `selectedTab`을 서재로.
- 404 → "이 문장은 지워졌어요"와 "확인". 그 밖의 실패 → "문장을 불러오지 못했어요", "다시 해 보기", "확인".

### 푸시 누르기 (RVW-03)

- `AppDelegate`(`@UIApplicationDelegateAdaptor`)가 `UNUserNotificationCenter` 대리자가 된다.
- `didReceive`: `userInfo["highlightId"]`가 `hl_`로 시작하는 문자열일 때만 `AppModel.openReviewCard(highlightId:reviewId:)`. 아니면 무시한다. `reviewId`는 `rv_` 문자열이면 담고 아니면 버린다.
- 앱이 앞에 있을 때 온 푸시(`willPresent`): 배너·목록·소리로 보인다. 저절로 카드를 열지 않는다.
- `AppModel`이 `.main`이 아니면 경로를 `pendingReviewCard`에 두고, `.main`이 되면 연다. `.signIn`이 되거나 `AuthEvent.loggedOut`이 오면 버린다. (위험: 권한)
- 카드가 떠 있을 때 `.signIn`이 되거나 `loggedOut`이 오면 `reviewCard`도 nil로 둔다. 다음 계정이 앞 계정 문장을 보지 않는다. (위험: 권한)

### 기기 등록 (RVW-01)

- `DeviceIdentity`: 처음 쓸 때 UUID를 만들어 `UserDefaults`에 둔다. 다시 설치하면 새 값이다.
- `PushRegistrar.registerIfAuthorized()`: 알림 권한이 `authorized`·`provisional`·`ephemeral`이면 `registerForRemoteNotifications()`를 부른다. 아니면 아무것도 하지 않는다. 권한을 묻지 않는다(③).
- `AppModel`이 `.main`이 될 때마다 부른다. ③은 권한을 받은 뒤 같은 메서드를 부른다.
- 토큰을 받으면(`didRegisterForRemoteNotificationsWithDeviceToken`) 소문자 16진수로 바꿔 `.main`이면 `PUT /me/devices/{deviceId} { platform: "ios", pushToken, appVersion }`(`CFBundleShortVersionString`). `.main`이 아니면 토큰만 두고 `.main`이 될 때 보낸다. 실패하면 이번 실행에서는 다시 보내지 않는다(다음 실행, 다음 토큰).
- 등록 실패(`didFailToRegister`)는 무시한다.
- 앱 타깃에 Push Notifications 권한(`aps-environment` development)을 더한다.
- 로그아웃 때 기기 해제(`DELETE /me/devices`)는 ⑤(SET-04).

### 서재 누르기 (MY-03, RVW-04)

- "최근에 먹은 문장" 줄 → 서재 스택에 그 `id`의 S13.
- "오늘의 복습 문장" 카드 → `openReviewCard(highlightId: todayReview.highlight.id, reviewId: todayReview.reviewId)`.

### 다른 폴더가 쓰는 것

②·③·⑤(`2026-11-09-ios-actions-books`, `2026-11-09-ios-settings`)가 이 이름에 기댄다. 이름을 바꾸면 그 폴더에 알린다.

- `DeviceIdentity.deviceId`: 이 기기의 `deviceId` 읽기(설정의 로그아웃 때 `DELETE /me/devices/{deviceId}`).
- `PushRegistrar.registerIfAuthorized()`: 권한을 받은 뒤 부른다(③, 설정에서 알림을 켤 때).
- `NotificationAuthorizing`(권한 상태 읽기, 권한 묻기)과 `RemoteNotificationRegistering`(`registerForRemoteNotifications`·`unregisterForRemoteNotifications`): 시스템을 감싼 프로토콜. 이 폴더는 권한 묻기와 해제를 부르지 않고 자리만 둔다.
- `HighlightDetailView(id:)`: S13 진입. 해보기 줄은 `onSelectAction: ((String) -> Void)?`(해보기 `id`)를 받는다. nil이면 누를 수 없다(이 폴더는 nil). ⑤가 S18로 잇는다.
- `MySentencesView(bookId:)`: 한 책으로 거른 채 연다(칩이 그 책). `bookId`가 nil이면 모든 책. 문장 탭은 nil로 연다.

### 로그

- 문장 글, 서명 주소, 푸시 토큰, 푸시 `userInfo` 전체를 로그에 남기지 않는다. 화면 모델 상태와 에러 값의 설명(`String(describing:)`)에도 서명 주소·토큰을 넣지 않는다.

### 같이 고칠 문서

- `docs/common/screens.md` 화면 이동 그림: `S03 -->|최근에 먹은 문장| S13`, `S03 -->|오늘의 복습 문장| S16`을 더하고 `S12 -.-> S13`을 실선으로. "확실하지 않은 이동"의 S12 → S13 줄과 "서재의 오늘의 복습 문장을 누를 때" 줄을 지운다.

## Decisions

- 범위: S12·S13(고치기·AI로 고치기·쪽수·지우기·사진 보기 포함)·S16, 기기 등록과 푸시 누르기, 서재 두 칸 누르기. 사람이 정함(intent Q1·Q2)
- 서재 오늘의 복습 문장 → S16. 사람이 정함(intent Q3)
- 원본 사진은 메모리 캐시에만, 인증 헤더 없는 `ephemeral` 세션으로 받는다. 버린 것: Caches 폴더(지우는 곳이 늚), 기본 URLCache 디스크(로그아웃해도 남음). 사람이 정함(R1) (위험: 데이터노출)
- 로그인 전에 누른 푸시는 `.signIn`·`loggedOut`이면 버린다. 버린 것: 다시 로그인한 뒤 열기(다른 계정이 남의 ID를 부름). 사람이 정함(R2) (위험: 권한)
- 서명 주소로 그림을 받을 때 API 클라이언트(인증 미들웨어)를 쓰지 않는다. 토큰이 객체 저장소로 가지 않는다 (위험: 데이터노출, 묻지 않음)
- 푸시 `highlightId`는 `hl_` 문자열만 받는다. 이상한 값으로 엉뚱한 경로를 부르지 않는다 (위험: 권한, 묻지 않음)
- 고치기·AI로 고치기·지우기·쪽수 저장은 요청 중 버튼을 끈다. AI로 고치기는 하루 50번 횟수를 쓰므로 두 번 누르면 두 번 센다 (위험: 중복, 묻지 않음)
- 검색은 0.3초 멈춘 뒤 부르고 앞 요청을 취소한다. 늦게 온 앞 응답이 새 결과를 덮지 않게 한다 (위험: 동시성, 묻지 않음)
- 검색어 길이(서버 100자)와 쪽수 범위(1~9999)는 앱에 박지 않는다. app-config에 없는 서버 값이라 서버 422 `message`를 보인다(루트 CLAUDE.md "정책 숫자")
- 기기 등록은 `.main`이 될 때마다 보낸다(실행마다 한 번꼴). 서버 PUT은 덮어쓰기라 같은 값이면 같다. 마지막으로 보낸 값을 두지 않아, 계정을 바꿔 로그인해도 새 계정으로 옮겨진다 (위험: 중복, 묻지 않음)
- `deviceId`는 `UserDefaults`. 키체인은 다시 설치해도 남아 옛 토큰 행을 이어받지만, 다시 설치하면 토큰도 새로 나와 이점이 없다
- S12에 오프라인 캐시를 두지 않는다. 문장 본문을 기기에 더 쌓지 않고, ①의 서재 캐시와 달리 앱을 여는 첫 화면이 아니다
- 목록 줄은 4줄에서 자른다. `design-system.md` "자르는 곳은 서재 카드뿐"과 다르지만 `v2-MySentences`가 4줄이고 누르면 전체를 본다(모양은 시안). 시안과 design-system을 맞추자고 알린다(Deferred)
- 바뀐 문장은 `AppModel`의 `HighlightChange`로 알린다. S12는 줄을 고치고, 서재는 다시 부른다. 버린 것: 화면이 보일 때마다 다시 부르기(목록 위치를 잃음)
- 복습 카드는 서재 값을 미리 그리지 않고 늘 상세를 부른다. 푸시와 서재 두 길을 한 길로
- 연관 출처 "같은 책"은 `bookId` 비교로 정한다(`v2-HighlightDetail`). 시안의 "다른 책"은 자리 글자로 보고 책 제목을 쓴다
- 바뀐 곳 세기는 공통 부분열로 직접 한다. 문장은 2000자까지라 O(n·m) 표로 충분하다
- 책 고르기 시트의 책 목록은 `GET /books`를 끝까지 한 번 받아 쓴다. 사용자당 책 수가 작다(book-library)
- 앱 시작 때 S13·S16 말고 다른 화면을 푸시로 열지 않는다. 다른 종류의 푸시는 없다(intent Out of scope)
- 기능 ID는 서버 기능 ID(MY, RVW)를 쓴다. 새 IOS ID를 만들지 않는다(②·⑤와 동시에 설계해 번호가 겹치지 않게)
- Dependencies: none (UserNotifications, UIKit은 시스템 프레임워크)

<!-- 읽음: ① start-library spec·intent(뼈대, 상대 날짜, 탭), highlight-my-sentences intent·spec·report(Assumptions, Changes), reminder-daily-review intent·spec(푸시 본문, todayReview)·report Changes, user-settings spec PUT·DELETE /me/devices, photo-capture spec PATCH /photos, review-look-back spec GET /photos/{id}/image, book-library spec GET /books 순서, openapi.yaml highlight·photo·device 스키마, conventions.md 엔드포인트 표·policies, screens.md 화면 표·이동·시안 지도, design-system.md 말투·화면 표기·SentenceCard, ios/CLAUDE.md, testing.md "Worker and iOS", risk.md, ios-components·ios-api-client report, APIClient 소스 목록, 캔버스 보드 10장(버전 1794114384-b0db) -->

## Verify

화면 모델 테스트는 가짜 `HighlightsAPI`·`PhotosAPI`·`DevicesAPI`·`BooksAPI`와 가짜 알림 센터·원격 등록을 쓴다. 패키지 테스트는 가짜 전송으로 요청과 응답 변환을 본다.

- 목록 (MY-01)
  - V1 (MY-01) 첫 쪽 3개 → 줄 3개 최근 순, 줄마다 문장·"[책 제목], 132쪽"·상대 날짜 / `page` null → "[책 제목]" / `book` null → 출처 줄 없음
  - V2 (MY-01) 첫 쪽 20개, `nextCursor` "c1" → 마지막 줄이 보임 → `cursor=c1` 1번. 같은 때 마지막 줄 보임을 두 번 더 → 요청 합 1번. 대조군: `nextCursor` null → 더 부르지 않음
  - V3 (MY-01) 둘째 쪽 연결 실패 → 앞 20줄 그대로, "더 불러오지 못했어요". 다시 해 보기에 200 → 줄 이어 붙음, 문구 없음
  - V4 (MY-01) 책 목록 `highlightCount` 12·9·0 → 머리 "최근에 남긴 순, 21개", 시트에 "모든 책 21개"와 책 2권(0권 책 없음), 순서는 `GET /books` 순서 / 책 목록 `nextCursor` "b1" → `cursor=b1`로 1번 더 부르고 합침
  - V5 (MY-01) 시트에서 책 A를 고름 → `GET /highlights?bookId=A` 첫 쪽, 칩 글자 A 제목, 머리 "최근에 남긴 순, 12개". 다시 "모든 책" → `bookId` 없이 첫 쪽
  - V6 (MY-01) 시트 "책 제목 찾기"에 제목 일부(대소문자 다름) → 그 책만 남음, `GET /books` 더 부르지 않음
  - V7 (MY-01) 고른 책이 404 → 칩 "모든 책", `bookId` 없이 1번 더 부름
  - V8 (MY-01) 모든 책, 검색어 없음, 빈 첫 쪽 → "아직 남긴 문장이 없어요" / 한 책 빈 첫 쪽 → "이 책에 남긴 문장이 없어요"
  - V9 (MY-01) 첫 쪽 연결 실패 / 500 → "문장을 불러오지 못했어요", 다시 해 보기에 200 → 목록. 대조군: 책 목록만 실패 → 목록은 보이고 머리 "최근에 남긴 순"(개수 없음)
  - V10 (MY-01) 당겨서 새로 고침, 책 A·검색어 "기억" 상태 → `bookId=A&q=기억` 커서 없이 1번
  - V67 (MY-01) `MySentencesView(bookId: A)`로 엶 → 첫 요청 `bookId=A`, 칩 글자 A 제목. 대조군: `bookId` nil → `bookId` 없이 첫 쪽
  - V60 (위험: 동시성) 책 A 첫 쪽 요청이 도는 중 책 B를 고름 → A 응답이 나중에 와도 화면과 칩은 B 결과. 대조군: A 응답이 먼저 오고 B를 고름 → B 결과
- 검색 (MY-02)
  - V11 (MY-02) "기" 입력, 0.1초 뒤 "기억" 입력, 0.3초 지남 → `q=기억` 1번, `q=기` 0번
  - V12 (MY-02) `q=기` 요청이 도는 중 `q=기억` 요청 → `q=기` 응답이 나중에 와도 화면은 `q=기억` 결과 / 대조군: 앞 요청이 취소됨
  - V13 (MY-02) "  기억  " → `q=기억` / 공백만 → `q` 없이 첫 쪽
  - V14 (MY-02) 검색 결과 빔 → "찾는 문장이 없어요" / 검색 중 머리 "검색 결과" / 422 → 검색 칸 아래 서버 `message`
- 상세 (MY-03)
  - V15 (MY-03) S12 줄 누름 → 그 `id`로 `GET /highlights/{id}`·`/similar` 각 1번. 상세의 문장·제목·"132쪽, 10월 24일에 먹음"(고정 시계 2026-11-08, Asia/Seoul) / `page` null → "10월 24일에 먹음" / `savedAt` 2025년 → "2025년 10월 24일에 먹음"
  - V16 (MY-03) `actions` todo 1·done 1 → 해보기 칸 2줄, done 줄만 체크 표시 / `actions` [] → 칸 없음
  - V68 (MY-03) `onSelectAction` nil → 해보기 줄 누를 수 없음 / 받는 클로저를 줌 → 줄을 누르면 그 해보기 `id`로 1번
  - V17 (MY-03) `photoId` 있음 → "원본"과 쪽수 고치기 메뉴 있음 / `photoId` null → "원본" 없음, 메뉴에 "문장 지우기"만
  - V18 (MY-03) 상세 404 → "지운 문장이에요" / 500 → "문장을 불러오지 못했어요". 대조군: `similar`만 500 → 상세는 보이고 연관 영역 없음
  - V19 (MY-03) 서재 "최근에 먹은 문장" 줄 누름 → 서재 스택에 그 `id`의 S13
- 원본 사진 (MY-03, 위험: 데이터노출)
  - V20 (MY-03) "원본" 누름 → `imageURL` 1번, 그 주소로 그림 요청 1번, 요청에 `Authorization` 헤더 없음. 사진 보기를 닫고 다시 엶 → `imageURL` 0번 더, 그림 요청 0번 더(메모리 캐시)
  - V21 (위험: 데이터노출) 그림을 받은 뒤 → 앱 Caches·Application Support·URLCache에 그 그림 파일·응답 없음. `AuthEvent.loggedOut` 뒤 같은 `photoId` → `imageURL` 다시 1번
  - V22 (MY-03) 받은 `expiresAt`이 지금보다 앞(지남), 그림을 아직 안 받음 → 그림 요청 전에 `imageURL` 1번 더 / 대조군: 지나지 않음 → 더 부르지 않음
  - V23 (MY-03) `imageURL` 409 / 그림 요청 연결 실패 → 사진 보기 "사진을 불러오지 못했어요", 다시 해 보기에 성공 → 그림
- 연관 있는 문장 (MY-04)
  - V61 (MY-04) `items` 4개 → 화면 3개(앞 3개). 대조군: 3개 → 3개
  - V24 (MY-04) `items` 3개(하나는 같은 책 171쪽, 하나는 다른 책 48쪽, 하나는 다른 책 쪽수 없음) → 순서대로 "같은 책, 171쪽", "[다른 책 제목], 48쪽", "[다른 책 제목]" / `items` [] → 영역 없음
  - V25 (MY-04) 연관 문장 누름 → 스택에 그 `id`의 S13이 하나 더 쌓임, 그 `id`로 `GET /highlights/{id}` 1번
- 직접 고치기 (MY-05)
  - V62 (MY-05) `/app-config`의 `highlightEditMaxLength` 2000 → 새 `AppConfigStore` 인스턴스가 2000을 읽음
  - V26 (MY-05) 지금 글 그대로 → 저장 꺼짐 / 공백만 → 꺼짐 / `highlightEditMaxLength`(5로 둠) 5자 → 켜짐, 6자 → 꺼짐 / 대조군: 이모지 섞인 5자 → 켜짐
  - V27 (MY-05) "  새 글  " 저장 → `PATCH` 본문 `editedText` "새 글", `editMethod` "manual". 200 → 시트 닫힘, 상세 글이 응답 `text`, `.edited` 1번
  - V28 (MY-05) 응답 전 저장 두 번 → `PATCH` 1번 / 422 → 서버 `message`, 시트 그대로 / 연결 실패 → "인터넷에 연결되어 있지 않아요", 시트 그대로. 대조군: 실패 뒤 다시 저장 → `PATCH` 합 2번
- AI로 고치기 (MY-05)
  - V29 (MY-05) 누름 → `ai-correction` 1번, 도는 중 다시 누름 → 합 1번. 대조군: 결과 시트를 닫고 다시 누름 → 합 2번
  - V30 (MY-05) `changed: true`, 지금 "생각을 다시 시자하게", 결과 "생각을 다시 시작하게" → "1곳 바뀜", 지운 글자 "자", 더한 글자 "작" / 두 곳이 떨어져 바뀜 → "2곳 바뀜" / 앞에 글자만 더함 → "1곳 바뀜"
  - V31 (MY-05) "적용" → `PATCH` 본문 `editedText` = `suggestedText`, `editMethod` "ai", 200 → 상세 글 바뀜, `.edited` 1번 / "취소" → `PATCH` 0번, 상세 그대로
  - V63 (위험: 중복) "적용" 응답 전 두 번 → `PATCH` 1번. 대조군: 연결 실패 뒤 다시 적용 → 합 2번
  - V32 (MY-05) `changed: false` → "고칠 곳을 찾지 못했어요", 적용 버튼 없음 / 429 → "오늘은 AI로 고치기를 다 썼어요. 내일 다시 해 주세요" / 503 → "지금은 AI로 고칠 수 없어요. 잠시 뒤에 다시 해 주세요" / 연결 실패 → "인터넷에 연결되어 있지 않아요". 넷 다 `PATCH` 0번
- 쪽수 고치기 (MY-05)
  - V33 (MY-05) 132 → 200으로 저장 → `PATCH /photos/{photoId}` 본문 `pageNumber: 200`, 응답 200 → 상세 "200쪽", `.edited` 1번 / 비우고 저장 → 본문 `pageNumber: null`, 상세 쪽수 없음
  - V64 (위험: 중복) 쪽수 저장 응답 전 두 번 → `PATCH /photos/{photoId}` 1번. 대조군: 실패 뒤 다시 저장 → 합 2번
  - V34 (MY-05) 422 → 서버 `message` 알림, 상세 그대로 / 409 → "지금은 쪽수를 고칠 수 없어요"
- 지우기 (MY-05)
  - V35 (MY-05) "문장 지우기" → 확인 알림 문구가 시안과 같음. "취소" → `DELETE` 0번 / "지우기" → `DELETE` 1번, 204 → S13 닫힘, `.deleted` 1번
  - V36 (MY-05) `DELETE` 404 → 204와 같이 닫힘, `.deleted` 1번 / 500 → "지우지 못했어요", 화면 그대로, `.deleted` 0번 / 응답 전 "지우기" 두 번 → `DELETE` 1번
- 바뀐 문장 알림 (MY-05)
  - V37 (MY-05) S12에 줄 3개, `.edited(가운데 id, "새 글", 200)` → 가운데 줄 "새 글", 출처 "…, 200쪽", `GET /highlights` 0번 더 / `.deleted(가운데 id)` → 줄 2개. 대조군: 목록에 없는 id → 줄 그대로
  - V38 (MY-05) 서재가 보이는 상태에서 `.edited` 또는 `.deleted` → `GET /library` 1번 더
- 복습 카드 (RVW-03·04)
  - V39 (RVW-03) `openReviewCard(hl_1, rv_1)` → `GET /highlights/hl_1`·`/similar` 각 1번, 머리 "오늘의 복습", 문장이 큰따옴표로 감싸짐, 출처 "[책 제목] 132쪽" / "3일 전에 먹음"(고정 시계)
  - V40 (RVW-03) 먹은 날: 같은 날 → "오늘 먹음", 하루 전 → "어제 먹음", 2025-12-31 → "2025년 12월 31일에 먹음"
  - V41 (RVW-03) `similar` 3개 → 연관 1개(첫 번째)만 / [] → 영역 없음 / 500 → 영역 없음, 카드는 보임
  - V42 (RVW-03) 연관 문장 누름 → 카드 안 스택에 S13 / "확인" → `reviewCard` nil, `selectedTab` 서재 / 문장 탭에서 연 카드의 닫기 → 같음
  - V43 (RVW-03) 상세 404 → "이 문장은 지워졌어요"와 확인 / 500 → "문장을 불러오지 못했어요", 다시 해 보기에 200 → 카드
  - V44 (RVW-04) 서재 오늘의 복습 카드 누름 → `reviewCard`의 `highlightId`가 `todayReview.highlight.id`, `reviewId`가 `todayReview.reviewId`
  - V45 (RVW-03) 카드가 떠 있을 때 `openReviewCard(hl_2)` → 카드가 hl_2를 부르고 보임
- 푸시 누르기 (RVW-03, 위험: 권한)
  - V46 (RVW-03) `.main`에서 `userInfo` `{ highlightId: "hl_1", reviewId: "rv_1" }` 누름 → `reviewCard` hl_1·rv_1 / `{ highlightId: "abc" }` → `reviewCard` nil / `highlightId` 없음 → nil / `{ highlightId: "hl_1", reviewId: 5 }` → hl_1, `reviewId` nil
  - V47 (RVW-03) 시작 분기 중(`.main` 전)에 누름 → 바로 열지 않음, `.main`이 됨 → `reviewCard` hl_1, `GET /highlights/hl_1` 1번
  - V48 (위험: 권한) 시작 분기 중에 누름 → `.signIn`이 됨 → 그 뒤 로그인해 `.main` → `reviewCard` nil, `GET /highlights/hl_1` 0번 / `.main` 전 `AuthEvent.loggedOut` → 같음. 대조군: `.signIn` 없이 `.main` → 열림(V47)
  - V65 (위험: 권한) 카드(hl_1)가 떠 있는 `.main`에서 `AuthEvent.loggedOut` → `reviewCard` nil, 다시 로그인해 `.main` → 카드 없음, `GET /highlights/hl_1` 0번 더. 대조군: `loggedOut` 없이 → 카드 그대로
  - V49 (RVW-03) 앱이 앞에 있을 때 온 푸시(`willPresent`) → 보이는 방식 배너·목록·소리, `reviewCard` nil
- 기기 등록 (RVW-01)
  - V50 (RVW-01) 권한 `authorized` → `.main`이 됨 → 원격 등록 1번 / `provisional` → 1번 / `denied`·`notDetermined` → 0번. 넷 다 권한 묻기 0번
  - V51 (RVW-01) `.main`에서 토큰 바이트 `0xAB 0x01` 받음 → `PUT /me/devices/{deviceId}` 1번, 본문 `platform` "ios", `pushToken` "ab01", `appVersion` = `CFBundleShortVersionString`
  - V52 (RVW-01) `deviceId`가 UUID 모양, 새 `DeviceIdentity` 인스턴스가 같은 값을 읽음 / `UserDefaults`를 비우면 다른 값
  - V53 (RVW-01) `.main` 전에 토큰 받음 → `PUT` 0번, `.main`이 됨 → 1번 / `.signIn`에서 토큰 받음 → 0번
  - V54 (RVW-01) `PUT` 실패 → 같은 실행에서 더 보내지 않음. 대조군: 새 토큰을 받음 → 1번 더
  - V66 (RVW-01) 등록 실패 콜백(`didFailToRegister`) → `PUT` 0번, 화면 상태 바뀜 없음
  - V55 (RVW-01) 로그아웃 뒤 다른 계정으로 `.main` → 원격 등록 1번 더, 받은 토큰으로 `PUT` 1번 더(같은 `deviceId`)
- 패키지
  - V56 (MY-01·02) `HighlightsAPI.list(bookId: "bk_1", query: "기억", cursor: "c1")` → 요청 `GET /highlights?bookId=bk_1&q=%EA%B8%B0%EC%96%B5&cursor=c1`, 응답 항목이 앱 모델로(`page` null, `book` null 포함)
  - V57 (MY-03·04·05) `detail`·`similar`·`edit`·`delete`·`aiCorrection`, `PhotosAPI.imageURL`·`changePageNumber`, `DevicesAPI.register` → 경로·방법·본문이 위 Design과 같음. `changePageNumber(nil)` 본문에 `"pageNumber": null`이 있음(키가 빠지지 않음)
  - V58 (MY-05) `edit`·`aiCorrection`의 서버 에러 응답 → `APIError.server(status:code:message:)`에 422 `VALIDATION_FAILED`, 429 `RATE_LIMITED`, 503 `AI_CORRECTION_UNAVAILABLE`
- 로그 (위험: 데이터노출)
  - V59 (위험: 데이터노출) V20·V27·V51 시나리오 뒤 화면 모델 상태와 에러 값의 `String(describing:)` → V20의 서명 주소 문자열과 V51의 토큰 "ab01"을 포함하지 않는다

## Deferred

- 원래 글로 되돌리기(`PATCH editedText: null`): 시안에 자리가 없다. 더 보기 메뉴에 둘지 디자인에서 정한다
- S13 해보기 줄 → S18, S15 → S13: ⑤(SEO-50)
- 알림 권한 묻기와 시간 시트: ③(SEO-51, ACT-06). ③은 권한을 받은 뒤 `PushRegistrar.registerIfAuthorized()`를 부른다
- 로그아웃·계정 삭제 때 기기 해제: ⑤(SET-04)
- `aps-environment` production(출시 빌드): 출시 준비 때. 서버 `APNS_ENVIRONMENT`와 같이 바꾼다
- 실제 푸시 받기와 누르기는 서명 팀이 있는 기기·시뮬레이터에서 사람이 확인한다. 테스트는 가짜 알림 센터로 본다
- 목록 4줄 자르기: `v2-MySentences`와 `design-system.md` "자르는 곳은 서재 카드뿐"이 다르다. 디자인 시스템 문서에 목록을 더할지 시안을 고칠지 정한다
- 책 줄의 책 표지: 시안의 회색 사각형은 원본 사진 작은 그림으로 채운다. 책 표지 이미지는 없다
