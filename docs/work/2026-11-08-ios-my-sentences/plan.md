# Plan: 내 문장, 문장 상세, 복습 카드 화면

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- ①(#184~#190)이 `AppModel`(`state`, `selectedTab`, `handle(AuthEvent)`), `MainTabView`(문장 탭은 `ComingSoonView`), `LibraryView`·`LibraryModel`, `AppConfigStore`, `RelativeDay`, 패키지 `BooksAPI.books(status:cursor:limit:)`(`status` 필수), `LibraryAPI`를 남겼다.
- `HighlightsAPI`·`PhotosAPI`·`DevicesAPI`, `AppDelegate`, 푸시 코드는 없다. 진행 중인 관련 PR 없음.

## Shape
- 패키지 `APIClient/Features/`: `HighlightsAPI`(list, detail, similar, edit, delete, aiCorrection), `PhotosAPI`(imageURL, changePageNumber), `DevicesAPI`(register)와 앱 모델(`Highlight`, `HighlightPage`, `HighlightDetail`, `SimilarHighlight`, `AICorrection`, `PhotoImageURL`). `BooksAPI.books`의 `status`를 `BookStatus?`로(nil이면 쿼리에 없음)
- 앱 `Features/MySentences`(`MySentencesModel(bookId:)`), `Features/HighlightDetail`(`HighlightDetailModel(id:)`, `TextDiff`, `PhotoImageLoader`), `Features/ReviewCard`, `Features/Push`(`DeviceIdentity`, `PushRegistrar`, `NotificationAuthorizing`, `RemoteNotificationRegistering`)
- `AppModel`에 `highlightChanges`(`HighlightChange` 흐름), `reviewCard: ReviewCardRoute?`, `pendingReviewCard`, `openReviewCard(highlightId:reviewId:)`, 사진 메모리 캐시(`NSCache`)를 더함. `App/AppDelegate`
- `AppConfig`·`AppConfigStore`에 `highlightEditMaxLength`
- 시계(`now`, `TimeZone`)와 시스템(알림 센터, 원격 등록, 그림 받기)은 프로토콜로 받아 테스트에서 가짜를 쓴다

## Verify
- 전체: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령(`xcodebuild test … -testPlan Chaekmeokja`)
- 단위별: 같은 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>` 또는 `-only-testing:APIClientTests/<스위트>`

## Units

### 1. 문장 탭에서 남긴 문장을 최근 순으로 넘겨 본다
- Branch: my-sentences-list
- Depends on: none
- Done when: MY-01(목록, 다음 쪽, 개수 머리 줄, 빈 상태, 불러오지 못함)
- Tests: V1, V2, V3, V8, V9, V56
- Touches: 앱 Features(MySentences, MainTabs), APIClient Features(HighlightsAPI list, BooksAPI `status` 선택)
- Risk: none
- Size: M

### 2. 책으로 거르고 검색한다
- Branch: my-sentences-filter-search
- Depends on: 1
- Done when: MY-01(책 고르기 시트, `MySentencesView(bookId:)`), MY-02
- Tests: V4, V5, V6, V7, V10, V11, V12, V13, V14, V60, V67
- Touches: 앱 Features(MySentences)
- Risk: 동시성
- Size: M

### 3. 문장 상세에서 문장, 해보기, 연관 있는 문장을 본다
- Branch: highlight-detail
- Depends on: 2
- Done when: MY-03(사진 제외), MY-04
- Tests: V15, V16, V17, V18, V19, V24, V25, V57, V58, V61, V68
- Touches: 앱 Features(HighlightDetail, MySentences, Library), APIClient Features(HighlightsAPI 나머지, PhotosAPI, DevicesAPI), `docs/common/screens.md`
- Risk: none
- Size: M

### 4. 원본 사진을 보고 확대한다
- Branch: highlight-photo
- Depends on: 3
- Done when: MY-03(원본 사진)
- Tests: V20, V21, V22, V23
- Touches: 앱 Features(HighlightDetail), App(AppModel 사진 캐시, 로그아웃 정리)
- Risk: 데이터노출
- Size: M

### 5. 문장을 직접 고치면 상세와 목록, 서재가 바뀐다
- Branch: highlight-edit
- Depends on: 4
- Done when: MY-05(직접 고치기, 바뀐 문장 알림)
- Tests: V26, V27, V28, V37, V38, V62
- Touches: 앱 Features(HighlightDetail, MySentences, Library), App(AppModel `HighlightChange`, AppConfigStore), APIClient Features(AppConfigAPI `highlightEditMaxLength`)
- Risk: 중복
- Size: M

### 6. AI로 고친 결과를 미리 보고 적용한다
- Branch: highlight-ai-fix
- Depends on: 5
- Done when: MY-05(AI로 고치기)
- Tests: V29, V30, V31, V32, V63
- Touches: 앱 Features(HighlightDetail)
- Risk: 중복
- Size: M

### 7. 쪽수를 고치고 문장을 지운다
- Branch: highlight-page-delete
- Depends on: 6
- Done when: MY-05(쪽수 고치기, 지우기)
- Tests: V33, V34, V35, V36, V64
- Touches: 앱 Features(HighlightDetail)
- Risk: 중복
- Size: S

### 8. 복습 푸시나 서재의 오늘의 복습 문장을 누르면 복습 카드가 열린다
- Branch: review-card
- Depends on: 7
- Done when: RVW-03, RVW-04(누르기)
- Tests: V39, V40, V41, V42, V43, V44, V45, V46, V47, V48, V49, V65
- Touches: 앱 Features(ReviewCard, Library, MainTabs), App(AppDelegate, AppModel 경로), `docs/common/screens.md`
- Risk: 권한
- Size: M

### 9. 알림을 켠 기기가 서버에 등록된다
- Branch: device-register
- Depends on: 8
- Done when: RVW-01(기기)
- Tests: V50, V51, V52, V53, V54, V55, V59, V66
- Touches: 앱 Features(Push), App(AppDelegate, AppModel `.main` 진입), 앱 권한 파일(`aps-environment`)
- Risk: 데이터노출
- Size: M

## App-only
- 실제 APNs 푸시 받기와 눌러 열기(서명 팀이 있는 기기·시뮬레이터)
- 사진 보기 두 손가락 확대, 라이트·다크·대비 증가·큰 글자에서 시안처럼 보이는지

## Rejected
- 패키지 API만 먼저 한 단위로: 혼자 테스트할 사용자 동작이 없다. 상세 단위가 V57로 패키지 API를 한꺼번에 더한다
- 고치기·AI·쪽수·지우기를 한 단위로: V가 16개라 리뷰가 커진다
- 복습 카드와 푸시 누르기를 나누기: 푸시 누르기의 Verify(V46~V48)가 카드를 띄워야 확인된다

## Deferred
- spec Deferred 그대로(원래 글로 되돌리기, S18·S15 잇기, 권한 묻기, 기기 해제, production `aps-environment`, 실제 푸시, 4줄 자르기, 책 표지)
