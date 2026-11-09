# Plan: 독서 세션 화면 (책 고르기, 독서 중, 촬영·업로드, 되짚어 보기)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- ①·④·⑥이 `AppModel`, `MainTabView`, `LibraryModel`(`startReading()`은 S04를 연다, `pending` 줄), `BookAddModel`(409 `BOOK_DUPLICATE`에 "책 보기"), `AppConfigStore`, `PhotoImageLoader`·`PhotoViewer`, 패키지 `LibraryAPI`·`BooksAPI`·`BookAddAPI`·`PhotosAPI`(image)를 남겼다.
- 생성 클라이언트에 `sessionStart/Get/End`, `photoRegister/Uploaded/ChangePageNumber/Image`, `reviewReview/Sentences/SaveDraft/Complete`가 이미 있다. 서버 `/app-config`에 `blurWarnBelow`는 없다. 진행 중인 관련 PR 없음.

## Shape
- 서버: `PolicyProperties.blurWarnBelow`(기본 0.3), `/app-config` `policies.blurWarnBelow`, openapi 두 사본
- 패키지 `APIClient/Features/`: `SessionsAPI`(start, get, end), `PhotoUploadAPI`(register, uploaded, changePage), `ReviewAPI`(review, sentences, saveDraft, complete), `Library.openSession`, `AppConfig.blurWarnBelow`·사진 정책 칸
- 앱 `Upload/`: `UploadQueue`(actor, `enqueue`, `trigger`, `pendingCount(sessionId:)`, `unregisteredCount(sessionId:)`, `localImage(photoId:)`, `removeAll()`), `PhotoStore`, `BackgroundUploader` 프로토콜, `PhotoProcessor`, `SessionFile`(`nextShotOrder`, 마치기 키)
- 앱 `Features/`: `BookPicker`, `Session`(`SessionRoute`, `SessionFlowView`, 임시 `.action`·`.summary`), `Reading`, `Capture`(`Camera`·문서 인식·시계 프로토콜), `Review`(`ReviewModel`, `PhotoSelection`, `OtherSentencesView`, `ManualInputSheet`)
- `AppModel.presentSession(_:)`, `presentedSession`, `uploadQueue`

## Verify
- 전체: `cd server && ./gradlew test`(단위 1), `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령
- 단위별: 같은 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>` 또는 `-only-testing:APIClientTests/<스위트>`

## Units

### 1. 앱이 흐림 기준을 설정에서 받는다
- Branch: blur-config
- Depends on: none
- Done when: CAP-03(서버 `/app-config` 칸)
- Tests: V60
- Touches: 서버 config·app-config 웹 계층, `docs/common/openapi.yaml`·iOS 사본, `docs/common/conventions.md`, APIClient Features(AppConfigAPI)
- Risk: 계약
- Size: S

### 2. 서재 "독서 시작"에서 책을 골라 독서를 시작한다
- Branch: book-picker
- Depends on: 1
- Done when: SES-01(책 고르기 시트, 세션 화면 띄우기)
- Tests: V1, V2, V3, V4, V5, V6, V77
- Touches: 앱 Features(BookPicker, Library, Session 뼈대), App(AppModel `presentSession`), APIClient Features(SessionsAPI start)
- Risk: 중복
- Size: M

### 3. 책을 추가하고 바로 시작하고, 앱을 열면 열린 세션으로 간다
- Branch: start-mode-open-session
- Depends on: 2
- Done when: SES-01(S04 시작 모드, "그 책으로 독서 시작", `openSession`), REV-13(이어서 하기 누르기)
- Tests: V7, V8, V9, V10, V11, V12, V78
- Touches: 앱 Features(Library 책 추가, Library), App(AppModel), APIClient Features(LibraryAPI `openSession`, BookAddAPI `details.bookId`)
- Risk: none
- Size: M

### 4. 찍은 사진이 뒤에서 올라가고, 끊겨도 같은 키로 다시 올라간다
- Branch: upload-queue
- Depends on: 3
- Done when: CAP-04(등록·PUT·완료 통보), CAP-05(다시 시도, 다시 열기)
- Tests: V29, V30, V31, V32, V33, V36, V37, V44, V67, V68, V70
- Touches: 앱 Upload(새), App(AppModel·AppDelegate 백그라운드 세션), APIClient Features(PhotoUploadAPI register·uploaded), `ios/CLAUDE.md`
- Risk: 작업유실, 중복, 동시성, 데이터노출
- Size: L

### 5. 갈 곳 없는 사진은 빠지고, 올라간 사진은 기한이 지나면 지워진다
- Branch: upload-queue-cleanup
- Depends on: 4
- Done when: CAP-05(로그아웃·사용자 바뀜), P-CAP-05·06(기기 사진 지우기)
- Tests: V34, V39, V40, V41, V42, V43, V69
- Touches: 앱 Upload, App(AppModel 로그아웃·`AuthEvent`), APIClient Features(AppConfig 사진 정책 칸)
- Risk: 작업유실, 데이터노출
- Size: M

### 6. 독서 중 화면에서 시간을 보고 독서를 끝낸다
- Branch: reading
- Depends on: 5
- Done when: SES-02(타이머), SES-03, intent "— S10·S11 자리"
- Tests: V13, V15, V16, V17, V18, V38, V66, V74, V79
- Touches: 앱 Features(Reading, Session 임시 화면, Library 문구), APIClient Features(SessionsAPI get·end)
- Risk: 중복, 시간
- Size: M

### 7. 찍은 사진을 줄이고 보정하고 흐림 점수를 잰다
- Branch: photo-processing
- Depends on: 6
- Done when: CAP-04(전처리)
- Tests: V26, V27
- Touches: 앱 Upload(PhotoProcessor), 테스트 리소스 이미지
- Risk: none
- Size: S

### 8. 카메라로 찍고, 다시 찍고, 흐림과 한도를 알린다
- Branch: capture
- Depends on: 7
- Done when: CAP-01·02, CAP-03(앱 흐림 카드), P-CAP-04, P-CAP-05(사진 앱 저장 안 함), SES-02(사진 수)
- Tests: V14, V19, V20, V21, V22, V23, V24, V28, V35, V71, V72
- Touches: 앱 Features(Capture, Reading), 앱 Info.plist(`NSCameraUsageDescription`)
- Risk: 중복
- Size: M

### 9. 되짚어 보기에서 분석된 사진부터 보고 표시한 문장이 골라져 있다
- Branch: review-load
- Depends on: 8
- Done when: REV-01·07, REV-15, REV-02~06·11(처음 선택, 표시 없음), CAP-06, intent "— 연결이 없을 때"
- Tests: V45, V46, V47, V48, V49, V50, V62, V63
- Touches: 앱 Features(Review, Session), APIClient Features(ReviewAPI review, PhotoUploadAPI changePage)
- Risk: 자원소모
- Size: L

### 10. 묶음을 나누고 되돌리고, 다른 문장과 직접 입력으로 고른다
- Branch: review-select
- Depends on: 9
- Done when: REV-02~06·11(나누기, 다시 합치기), REV-14, REV-08·10(직접 입력)
- Tests: V51, V52, V53, V54
- Touches: 앱 Features(Review `PhotoSelection`, OtherSentences, ManualInput), APIClient Features(ReviewAPI sentences)
- Risk: none
- Size: M

### 11. 고른 것을 저장하고, 멈췄다 이어 하고, 마치면 내 문장이 된다
- Branch: review-complete
- Depends on: 10
- Done when: REV-12, REV-13(저장하고 닫기), REV-08·10(건너뛰기)
- Tests: V55, V56, V57, V58, V59, V61, V65, V73, V75, V76
- Touches: 앱 Features(Review, Session), 앱 Upload(SessionFile 마치기 키), APIClient Features(ReviewAPI saveDraft·complete)
- Risk: 중복, 데이터노출
- Size: M

### 12. 글자를 못 읽은 사진을 다시 찍어 같은 자리에 넣는다
- Branch: review-retake
- Depends on: 11
- Done when: REV-08·10(다시 찍기)
- Tests: V25, V64
- Touches: 앱 Features(Review, Capture 다시 찍기 모드), `docs/common/screens.md`
- Risk: none
- Size: S

## App-only
- 실제 카메라, 문서 영역 인식 테두리, 앱이 종료된 동안 백그라운드 PUT이 이어지고 앱을 깨우는 것(CAP-04)
- 썸네일 진행 막대와 카드 모양, 세션 화면이 탭을 가리는 전체 화면, 라이트·다크·대비 증가·큰 글자에서 시안처럼 보이는지
- 사진 카드 원본 확대, 앞 사진으로 쓸어 넘기기 손짓

## Rejected
- 패키지 API만, 큐만 먼저 한 단위로: 혼자 테스트할 사용자 동작이 없다. 큐는 "올라간다"가 동작이라 단위 4로 둔다
- S05를 큐 앞에: S05 사진 수와 독서 끝 갈 곳(V15·V16)이 큐를 본다
- 폴더를 둘로 다시 나누기: `/slice`는 spec을 바꾸지 않는다. report.md Read first에 적는다

## Deferred
- spec Deferred 그대로(흐림 기준값 다시 정하기, `BGTaskScheduler`, 앞 사용자 폴더 지우기, 책 삭제 때 기기 사진, SET-04, S10·S11, 캔버스 고치기, 화면 지표)
