# Plan: 화면 문구와 배치 다듬기 (QA13 낮음 11개, 보통 6개)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- 열린 PR 없음. 바꿀 곳은 모두 main에 있다: `SettingsModel.permissionBannerText`, `HighlightDetailModel.dateLine`, `ReviewCardModel.eatenLine`, `MySentencesModel` 줄의 `footerText`, `LibraryModel.allReadingBooksText`, `ReviewModel.nextButtonText`, `ActionSuggestModel.title`(상수), `Camera.configure()`(실패를 알리지 않음), `CaptureModel` 상태(`denied` 있음, `cameraUnavailable` 없음), 서버 `application.yml` 두 값(500, 2000).
- 먼저 머지: 고칠 머지된 테스트 spec Decisions의 17곳(iOS 13 파일, 서버 4 파일). 모두 판정 줄이라 옛·새 값을 함께 받거나 부딪히는 판정을 빼는 폴더 없는 PR로 연다(/build가 연다, 머지는 사람).

## Shape

- 서버: 설정 값 두 개만(`manual-text-max-length` 1000, `highlight-edit-max-length` 1000). 코드·마이그레이션 없음.
- iOS 새 이름: `MySentencesModel` 줄의 출처 값과 날짜 값 둘(`sourceText`, `dateText`), `MySentencesModel.showsTools`, `FirstPhotoStore`(UserDefaults 키 하나, `hasTakenFirstPhoto`), `ReadingModel.showsFirstPhotoTip`, `CaptureModel` 상태 `cameraUnavailable`과 `retryCamera()`, `Camera` 설정 실패 알림(가짜 카메라로 바꿔 끼울 수 있게).
- iOS 바뀌는 값: `HighlightDetailModel`은 출처 줄과 날짜를 나눠 낸다(`sourceLine`, `dateLine`), `ReviewCardModel`은 `eatenLine` 대신 날짜만, `LibraryModel.allReadingBooksText` "N권 더 보기", `ReviewModel.nextButtonText` 숫자 없음, `ActionSuggestModel.title` 상수와 실패 제목.
- 다른 모듈에 공개할 것 없음. 패키지(`Packages/*`)는 `DSCheckMark`·`dsSecondary`·`dsPrimary`를 쓰기만 한다.

## Verify

- 서버: `cd server && ./gradlew test --tests '*Rev10ManualTexts*' --tests '*My05Edit*'`, 전체 `./gradlew test`
- iOS: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트(`-derivedDataPath build/DerivedData`, `timeout 1800`). 단위별은 `-only-testing:ChaekmeokjaTests/<테스트 파일>`

## Units

### 1. 문장 글자 상한이 1000자 하나다
- Branch: text-limit-1000
- Depends on: none
- Done when: MY-05, REV-08·10 (18)
- Tests: V27, V28, V29, V30
- Touches: server 설정(`review`, `highlight` 정책 값)
- Risk: 자원소모
- Size: S

### 2. 설정과 계정 지우기 화면이 이름, 색, 틀을 맞춘다
- Branch: settings-polish
- Depends on: none
- Done when: SET-01 (07, 23), SET-04, SET-05 (19, 20)
- Tests: V1, V2, V3, V26
- Touches: iOS Settings, AccountDelete 화면
- Risk: none
- Size: S

### 3. 출처 줄이 "책 제목, N쪽"과 오른쪽 날짜 한 형식이다
- Branch: source-line
- Depends on: none
- Done when: MY-03, IOS-22, MY-01, MY-07 (08), IOS-22, MY-04 (21), IOS-19 카드
- Tests: V4, V5, V6, V7, V8, V31
- Touches: iOS HighlightDetail, ReviewCard, MySentences, ActionDetail, Library 화면
- Risk: none
- Size: M

### 4. 접고 펴는 곳이 한 모양이다
- Branch: disclosure
- Depends on: none
- Done when: LIB-01, MY-06, SES-01, LIB-04, REV-14 (09)
- Tests: V9, V10, V11, V12
- Touches: iOS Library, ActionList, BookPicker, BookDetail, Review 화면
- Risk: 자원소모 (읽는 책 끝까지 받기)
- Size: M

### 5. 빈 탭과 가장 큰 글자에서 줄이 한 모양이다
- Branch: empty-and-large-text
- Depends on: none
- Done when: MY-01, MY-06, LIB-01 (10, 14)
- Tests: V13, V14, V15, V18
- Touches: iOS Library, MySentences, ActionList 화면
- Risk: none
- Size: M

### 6. 버튼과 제목이 하는 일을 말한다
- Branch: honest-labels
- Depends on: none
- Done when: LIB-04 (11), LIB-03 (12), REV-12 (13), ACT-02, ACT-04 (15)
- Tests: V16, V17, V19, V20
- Touches: iOS BookDetail, BookAdd, Review, ActionSuggest 화면
- Risk: none
- Size: M

### 7. 첫 독서 팁과 카메라를 못 켤 때의 안내
- Branch: first-photo-and-camera
- Depends on: none
- Done when: SES-02 (17), CAP-01 (22)
- Tests: V21, V22, V23, V24, V25
- Touches: iOS Reading, Capture 화면, 앱 타깃 저장(UserDefaults)
- Risk: none
- Size: M

### 8. 화면 규칙이 문서에 있다
- Branch: design-rules-doc
- Depends on: 2, 3, 4, 5, 6
- Done when: 06, 08·09·10·15 문서 규칙, `screens.md` S17, `conventions.md` 앱 설정 예시
- Tests: V32
- Touches: docs(`design-system.md`, `screens.md`, `conventions.md`), iOS 테스트(문서 읽기)
- Risk: none
- Size: S

## App-only

- 큰 글자(XXXL, AX5)와 다크 모드에서 서재, S12, S14, 설정, 빈 상태 세 탭, 계정 지우기 모양(시뮬레이터 스크린샷, spec Deferred)
- S05 팁 카드, 카메라 실패 화면의 실제 모습

## Rejected

- 화면마다 단위 하나: 출처 줄·접기처럼 여러 화면이 같이 바뀌어야 한 모양이 되는 것을 나누면 중간 층에서 다시 어긋난다
- 문서를 단위마다 나눠 고치기: V32 한 줄이 문서 전체를 보므로 마지막 단위에 모은다

## Deferred

- spec Deferred 그대로(큰 글자·다크 모드 스크린샷, 탭 제목 크기, "책 추가 = 바로 독서 시작" 동작, 1000자 넘는 기존 문장 안내)
