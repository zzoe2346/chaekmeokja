# Spec: 독서 세션 화면 (책 고르기, 독서 중, 촬영·업로드, 되짚어 보기)

intent: [intent.md](intent.md) · previous: 2026-11-08-ios-start-library (아직 머지 안 됨, 뼈대를 이어받는다)
depends: 2026-11-08-ios-start-library (`AppModel`, `MainTabView`, `LibraryView`·`LibraryModel`, `BookAddSheet`, `APIClient/Features`의 `LibraryAPI`·`BooksAPI`, 상대 날짜를 만든다)
roadmap: none
linear: SEO-48
screens: v2-BookPicker, v2-Reading, v2-Capture, v2-CaptureBlur, v2-CameraDenied, v2-PhotoLimit, v2-Review, v2-ReviewNoMark, v2-ReviewMore, v2-ReviewSplit, v2-ReviewLowOCR, v2-ReviewUpload, v2-ManualInput, v2-Offline, v2-LoadError (캔버스 버전 1794114384-b0db)

## Design

API 계약은 `/app-config`에 칸 하나를 더하는 것만 바꾼다(아래 "흐림 기준"). 나머지는 앱과 `APIClient` 패키지만 고친다. 서버 동작 기준은 [`2026-11-05-session-reading`](../2026-11-05-session-reading/spec.md)(SES), [`2026-11-05-photo-capture`](../2026-11-05-photo-capture/spec.md)(CAP), [`2026-11-05-review-look-back`](../2026-11-05-review-look-back/spec.md)(REV).

### 흐름

```
서재 ─ 독서 시작 ─→ 책 고르기 시트 ─ 책 ─→ POST /sessions ─→ 세션 화면(전체 화면, 탭 숨김)
         │ 책 0권 → S04(시작 모드) ─ 201 → POST /sessions          ├ .reading(S05) ⇄ S06 카메라
         └ 이어서 하기(review) ─────────────────────────────────→ ├ .review(S08, S07·S09 포함)
앱 열기 / 앞으로 옴: GET /library openSession ─────────────────→ ├ .action(임시, ③)
                                                                 └ .summary(임시, ③)
S05 독서 끝 → POST …/end → reviewing 또는 이 세션의 큐에 사진 남음 → .review, 아니면 .summary
S08 마치기 → POST …/review/complete → next: action → .action, summary → .summary
```

- 세션 화면은 서재 위에 `fullScreenCover`로 띄운다. 안에서 `SessionRoute`(`reading`, `review`, `action`, `summary`, 모두 `sessionId`를 가짐)를 바꿔 그린다.
- `.action`·`.summary`는 "서재로 돌아가기" 버튼 하나가 있는 임시 화면이다. 누르면 세션 화면을 닫고 서재를 다시 불러온다. ③이 바꾼다.
- 세션 화면을 띄우는 곳은 `AppModel.presentSession(_:)` 하나다. 이미 띄워져 있으면 무시한다.

### 놓는 곳

```
ios/Chaekmeokja/
├── App/              AppModel에 uploadQueue, presentedSession 더함
├── Upload/           UploadQueue(actor), PhotoStore(디스크), BackgroundUploader(URLSession 감싸기), PhotoProcessor(전처리, 흐림 점수)
└── Features/
    ├── BookPicker/   BookPickerSheet, BookPickerModel
    ├── BookAdd/      (①) 시작 모드, "그 책으로 독서 시작" 더함
    ├── Library/      (①) 독서 시작 → 책 고르기, 이어서 하기 누르기, openSession
    ├── Session/      SessionFlowView(SessionRoute), 임시 .action·.summary 화면
    ├── Reading/      ReadingView(S05), ReadingModel
    ├── Capture/      CaptureView(S06), CaptureModel, Camera(AVFoundation 감싸기)
    └── Review/       ReviewView(S08), ReviewModel, PhotoSelection(선택·나누기 규칙), OtherSentencesView(S09), ManualInputSheet, PhotoViewer
ios/Packages/APIClient/Sources/APIClient/Features/
    SessionsAPI(start, get, end), PhotosAPI(register, uploaded, changePage, image), ReviewAPI(review, sentences, saveDraft, complete), LibraryAPI에 openSession
```

- 화면 모델은 `Features/` 프로토콜만 받는다(ADR 0029·0030). 카메라, 문서 인식, 백그라운드 전송, 시계, 설정 열기는 프로토콜로 받아 테스트에서 가짜를 쓴다.

### 책 고르기 시트 (SES-01, `v2-BookPicker`)

- 서재 "독서 시작"이 연다. ①의 S04 열기를 바꾼다. 서재의 `readingBookTotal`과 `finishedBookCount`가 모두 0이면 시트 없이 S04를 시작 모드로 연다.
- 칸:
  - "마지막으로 읽은 책": `GET /books?status=reading`의 첫 책이 `lastReadAt`을 가지면 그 책 하나.
  - "읽는 중": 나머지 읽는 책, 서버 순서(최근 순). 끝에 닿으면 `nextCursor`로 다음 쪽.
  - 줄마다 제목, 오른쪽에 `lastReadAt` 상대 날짜(①의 규칙, 없으면 비움). 시안의 "지난번 132쪽"은 그리지 않는다(①과 같은 이유).
  - 접힌 "다 읽은 책 N권"(N = 서재 `finishedBookCount`). 펼치면 `GET /books?status=finished`(limit 20, `nextCursor`로 이어서).
  - 맨 아래 "새 책 추가" → S04 시작 모드.
- 책을 누르면 `POST /sessions { bookId }`. 요청 중에는 모든 줄이 꺼진다.
  - 201 → 시트를 닫고 `presentSession(.reading)`.
  - 409 `SESSION_ALREADY_OPEN` → 시트를 닫고 `details.sessionId`로 `.reading`.
  - 404 → "책을 찾지 못했어요"를 보이고 목록을 다시 불러온다.
  - 연결 실패 → "인터넷에 연결되어 있지 않아요". 5xx → "잠시 뒤에 다시 해 주세요". 둘 다 시트 그대로.

### S04 시작 모드 (SES-01, LIB-03)

- ①의 책 추가 시트에 `mode: .add | .addAndStart`를 더한다. 버튼 이름은 그대로 "추가".
- `.addAndStart`에서 201 → `POST /sessions`(새 책) → 시트를 닫고 `.reading`. 세션 시작의 응답 처리는 책 고르기 시트와 같다.
- 두 모드 모두 409 `BOOK_DUPLICATE`이면 ①의 문구 아래 "그 책으로 독서 시작" 버튼을 보인다. 누르면 `details.bookId`로 `POST /sessions`.

### 열린 세션으로 가기 (SES-01)

- ①의 `Library` 앱 모델에 `openSession { id, bookId, startedAt, photoCount }`를 더한다(서버 응답에 이미 있다).
- 서재가 `GET /library`를 받을 때마다(처음, 당겨서 새로 고침, 앞으로 옴) `openSession`이 있고 세션 화면이 떠 있지 않으면 `presentSession(.reading(id))`.
- 서재 캐시(오프라인)의 `openSession`으로는 띄우지 않는다. 서버가 6시간이 지나 닫았을 수 있다.

### 이어서 하기 (REV-13)

- 서재 `pending`의 `type: review` 줄을 누르면 `presentSession(.review(sessionId))`. `type: action` 줄은 ③이 붙인다.

### S05 독서 중 (SES-02·03, `v2-Reading`)

- 들어올 때 `GET /sessions/{id}`.
  - `open` → 화면을 그린다.
  - `reviewing` → `.review`, `done` → 이 세션의 큐에 사진이 남았으면 `.review`, 아니면 `.summary`(자동 종료된 세션).
- 위: 가운데 책 제목, 오른쪽 "사진 N장". 시안의 왼쪽 닫기 버튼은 두지 않는다(SES-03 "독서 끝 말고 나가는 길 없음").
- 가운데 타이머: 지금 − `startedAt`, 1시간 미만 `mm:ss`, 넘으면 `h:mm:ss`. 1초마다 다시 그린다. 아래 "책에 집중하세요".
- 사진 수 N = 서버 `photoCount` + 이 세션의 큐에서 아직 등록되지 않은 사진 수. 찍어 큐에 넣는 즉시 는다.
- 아래: 촬영 버튼(S06), "독서 끝".
- 독서 끝: 누른 시각을 `endedAt`으로 잡아 `POST /sessions/{id}/end { endedAt }`. 요청 중 버튼 꺼짐.
  - 200 → 응답 `status`가 `reviewing`이거나 이 세션의 큐에 사진이 남았으면 `.review`, 아니면 `.summary`.
  - 연결 실패 → "인터넷에 연결되어 있지 않아요"와 다시 해 보기. 다시 보낼 때 처음 잡은 `endedAt`을 쓴다. 서버는 이미 끝난 세션에 지금 값을 200으로 주므로(멱등) 응답을 잃었어도 같은 길로 간다.
  - 404 → 세션 화면을 닫고 서재에 "독서를 찾지 못했어요"(책을 다른 기기에서 지움).
- 화면이 꺼지지 않게 하지 않는다(타이머는 시작 시각으로 센다).

### S06 촬영 (CAP-01·02·03, P-CAP-01·02·04)

- 카메라 권한: 처음이면 묻는다. 거절·제한이면 `v2-CameraDenied`("카메라를 쓸 수 없어요", "설정 열기"는 앱 설정 화면을 연다). Info.plist `NSCameraUsageDescription`을 더한다.
- 미리 보기에서 문서 영역 인식(Vision)을 돌려 찾으면 테두리와 "페이지를 찾았어요"를 보인다.
- 셔터 → 전처리(아래) → 흐림 점수가 `blurWarnBelow` 미만이면 흐림 카드, 아니면 썸네일 카드.
  - 썸네일 카드(`v2-Capture`): "저장할게요"와 진행 막대가 `thumbnailSeconds` 동안 찬다. "다시 찍기"를 누르면 그 사진을 버리고 셔터를 기다린다. 시간이 다 되면 확정하고 S05로 돌아간다.
  - 카드가 떠 있을 때 셔터를 다시 누르면 앞 사진을 바로 확정하고 새로 찍는다.
  - 흐림 카드(`v2-CaptureBlur`): "흐리게 찍혔어요", "다시 찍을까요?", "그대로 쓰기"(확정 후 S05), "다시 찍기"(버림). 카드가 있는 동안 셔터는 꺼진다.
  - 닫기: 떠 있는 썸네일이 있으면 확정하고 S05로. 흐림 카드가 떠 있으면 버리고 S05로.
- "확정"은 큐에 넣는 것이다(아래). 그 전에는 서버에 아무것도 보내지 않는다(CAP-02는 기기 안에서 끝난다).
- 한도: S05 사진 수가 `maxPhotosPerSession` 이상이면 셔터가 `v2-PhotoLimit`을 띄운다("이번 독서에서는 50장까지 찍을 수 있어요"의 50은 그 값). "닫기"는 카메라에 남고, "독서 끝"은 카메라를 닫고 S05 독서 끝과 같다.
- 다시 찍기 모드(REV-08): S08이 `replacesPhotoId`와 그 사진의 `shotOrder`를 넘겨 연다. 한 장만 찍는다. 확정하면 S08로 돌아간다. 이때는 한도를 보지 않는다(서버도 세지 않는다).

### 전처리 (CAP-04, `ios/CLAUDE.md` "앱이 책임지는 것")

1. 문서 영역 인식으로 찾은 네 모서리로 원근 보정. 못 찾으면 원본 그대로.
2. 긴 변 2048px로 줄인다(작으면 그대로).
3. JPEG 품질 0.75. 사진 앱에 저장하지 않는다(P-CAP-05).
4. 흐림 점수: 회색조 긴 변 1024px에서 라플라시안 분산 `v`, `blurScore = v / (v + 100)`(0~1, 클수록 선명). 서버에 `blurScore`로 보낸다.

### 업로드 큐 (CAP-04·05, P-CAP-03·06)

`AppModel`이 갖는 `UploadQueue`(actor) 하나가 모든 사진을 다룬다. 화면은 이것을 보기만 한다.

**디스크** (Application Support `Photos/<userId>/<key>/`, 파일 보호 `completeUntilFirstUserAuthentication`, 백업 제외)

| 파일 | 뜻 |
| --- | --- |
| `photo.jpg` | 전처리한 사진 |
| `meta.json` | `key`(Idempotency-Key, UUID), `sessionId`, `shotOrder`, `pageNumber`(null), `byteSize`, `blurScore`, `replacesPhotoId`, `state`, `photoId`, `uploadedAt`, `createdAt` |

- 쓰기는 임시 파일에 쓴 뒤 이름 바꾸기. 넣기는 `photo.jpg`를 먼저, `meta.json`을 나중에 쓴다. `meta.json`이 없는 폴더는 시작할 때 지운다.
- 세션마다 `Photos/<userId>/sessions/<sessionId>.json`에 `nextShotOrder`를 둔다. S05에 들어올 때 max(그 값, 서버 `photoCount` + 1)로 맞춘다.
- 세션 json을 읽지 못하면(쓰다 만 파일, 깨진 JSON) 없는 것으로 보고 지운다. `nextShotOrder`는 서버 `photoCount` + 1, 마치기 키는 새로 만든다.

**상태와 단계**

```
captured ─ POST /sessions/{id}/photos (key) ─→ registered ─ PUT uploadUrl(백그라운드) ─→ put
put ─ POST /photos/{id}/uploaded ─→ uploaded(캐시로 남음)
```

- 단계 하나가 실패하면 그 상태에 머문다. 한 번 도는 때(트리거)마다 사진 하나의 단계는 한 번만 시도하고, 그 안에서 되풀이하지 않는다. 다시 도는 때: 앱이 앞으로 올 때, 연결이 돌아올 때(`NWPathMonitor`), 새 사진을 넣을 때, 백그라운드 전송이 앱을 깨울 때. 같은 사진은 한 번에 하나의 단계만 돈다.
- 등록과 완료 통보는 API(토큰 필요), PUT은 백그라운드 `URLSession`(`uploadTask(fromFile:)`, 받은 `uploadHeaders`)이다. 앱이 종료돼도 시스템이 PUT을 이어 하고, 끝나면 앱을 깨운다(`handleEventsForBackgroundURLSession`). 깨어나면 완료 통보를 부른다.
- 등록 응답 처리:
  - 201·200 → `registered`, `photoId`와 주소를 둔다.
  - 409 `SESSION_CLOSED`, 404(세션이 없어짐) → 갈 곳이 없다. 큐에서 지운다.
  - 409 `PHOTO_LIMIT_REACHED` → 큐에서 지우고 S05·S06이 보고 있으면 `v2-PhotoLimit`.
  - 409 `INVALID_STATE`(같은 자리, 바꿀 사진이 이미 바뀜) → 큐에서 지운다.
  - 413·422 → 앱 버그다. 큐에서 지우고 에러 코드만 로그에 남긴다.
  - 연결 실패·5xx → `captured`에 머문다.
- PUT 실패(연결, 주소 만료 403) → 같은 키로 다시 등록해 새 주소를 받는다(서버가 같은 `photoId`를 준다, ADR 0010).
- 완료 통보: 202 → `uploaded`. 409 `UPLOAD_NOT_FOUND` → 다시 등록부터. 409 `INVALID_STATE`(바뀐 사진)·404(책을 지워 사진이 없어짐) → 큐에서 지운다.
- 보이는 값: `pendingCount(sessionId:)`·`pendingCount`(`uploaded`가 아닌 수), `unregisteredCount(sessionId:)`, `localImage(photoId:)`. ⑤의 로그아웃 막기(SET-04)와 계정 삭제 확인은 `pendingCount`를 본다.
- 지우기 입구: `removeAll()`(지금 사용자 폴더 전체, 사용자가 한 로그아웃과 ⑤의 계정 삭제 202 뒤). 지운 책의 사진은 등록·완료 통보가 404를 받아 큐에서 빠진다(위 등록 응답 처리).

**지우기** (P-CAP-06)

- `uploaded` 사진은 원본 보기 캐시로 남긴다. 앱이 앞으로 올 때 `uploadedAt`이 `localPhotoCacheDays`일보다 오래된 것(정확히 그 날수면 남김), 그리고 합이 `localPhotoCacheMB`를 넘으면 오래된 것부터 지운다. `uploaded`가 아닌 것은 지우지 않는다.
- 다시 찍기로 바뀐 사진(`replacesPhotoId`의 캐시)은 새 사진이 등록되면 지운다.
- 로그아웃: 사용자가 한 로그아웃(⑤, 큐가 비어야 됨)은 그 사용자 폴더를 지운다. `AuthEvent.loggedOut`은 `uploaded` 캐시만 지우고, 남은 사진은 같은 사용자가 다시 로그인하면 이어서 올린다. 다른 사용자는 앞 사용자 폴더를 읽지 않는다.

### S08 되짚어 보기 (REV-01~08·10~15, CAP-06)

**불러오기**

- `GET /sessions/{id}/review`. 연결 실패 → `v2-Offline` 모양 "연결되면 되짚어 볼 수 있어요"와 닫기. 서버 에러 → `v2-LoadError` 모양 "불러오지 못했어요" / "다시 해 보기".
- `pollAfterMs`가 있으면 그 간격으로 `If-None-Match`(받은 `ETag`)를 붙여 다시 부른다. 304면 그대로. 화면이 안 보이거나 앱이 뒤로 가면 멈추고, 돌아오면 바로 한 번 부른다.
- 넘겨 볼 사진: 서버 사진 중 `registered`를 뺀 것(`shotOrder` 순)과, 이 세션의 큐에서 다시 찍기로 넣었지만 아직 서버에 없는 사진(그 `shotOrder` 자리, 기기 썸네일과 "올리는 중"). 위 오른쪽 "i / N".
- 위쪽 띠:
  - 이 세션 큐 `pendingCount` > 0 → `v2-ReviewUpload` "N장 올리는 중" / "연결되면 찍은 순서 자리에 들어가요".
  - `progress.ready` < `progress.total` → ProgressBanner "소화 중" "N장 중 M장"(N = 서버 사진 수에서 `registered` 뺀 수, M = 그중 `ready`·`low_ocr`·`failed`).
- 서버에 `registered`로 남았지만 기기 큐에 없는 사진(앱을 다시 깐 경우)은 보이지 않고 막지도 않는다. 서버도 확정에서 뺀다(review-look-back R3).

**사진 한 장**

- 사진 카드: 썸네일(기기 사진, 없으면 원본을 받아 줄여 캐시), 쪽수(없으면 "쪽수 넣기"), "N번째 사진", "탭해서 원본 보기, 쪽수 고치기". 누르면 메뉴: "원본 보기"(확대, 기기 사진 또는 `GET /photos/{id}/image`), "쪽수 고치기"(1~9999 숫자, `PATCH /photos/{id}`, 비우면 `null`).
- `queued`·`processing`: 카드 아래 "소화 중이에요"와 뼈대. 다시 부를 때 채운다.
- `ready`:
  - `marked`가 있으면 "표시한 문장"(미리 선택), 그 아래 "추천 문장"(선택 안 됨).
  - `marked`가 없으면 "이 페이지의 핵심 문장"으로 추천을 큰 카드로 위에(`v2-ReviewNoMark`, 선택 안 됨).
  - 그 아래 접힌 "이 페이지의 다른 문장 보기"와 `otherSentenceCount`. 0이면 숨긴다.
  - 문장은 끝까지 보인다(REV-11, SelectRow).
- `low_ocr`·`failed`(`v2-ReviewLowOCR`): WarningCard 인식 실패 "글자를 잘 읽지 못했어요", 버튼 "다시 찍기"(주요), "직접 입력하기", "건너뛰기". 건너뛰기는 `skipped: true`로 남기고 다음 사진으로. 직접 입력한 문장이 있으면 그 목록과 "다음 사진" 버튼을 보인다.

**선택 규칙** (`PhotoSelection`, 서버 확정 규칙과 같은 모양)

- 상태는 겹치지 않는 선택 범위 목록 `[start, end]`과 직접 입력 목록이다. 처음 값: `draft`가 있으면 그것, 없으면 표시 묶음마다 하나(추천은 넣지 않음).
- 줄 하나는 범위 하나다. 체크를 누르면 그 범위 전체가 들어가거나 빠진다. 범위 안 문장 하나만 빼는 동작은 없다.
- 나누기(REV-04): 2문장 범위는 "나누기"로 바로 두 범위. 3문장 이상은 문장 사이마다 "여기서 나누기"가 생기고 자리를 고른 뒤 "완료". 나뉜 범위는 모두 선택된 채다.
- 다시 합치기(REV-05): 이 사진에서 나눈 자리에 "나눴어요"와 "다시 합치기". 누르면 원래 범위. 사진을 떠나면 나눈 기록은 버리고 범위만 남는다(그다음엔 합치기가 없다).
- 다른 문장(REV-14, S09, `v2-ReviewMore`): 펼치면 `GET /photos/{id}/sentences`로 받은 페이지 문장 전체를 `idx` 순으로, 위 카드 대신 보인다. 표시한 문장·추천 문장은 제자리에 꼬리표. 선택된 범위에 든 문장을 누르면 그 범위가 빠진다. 아닌 문장을 누르면 한 문장 범위가 들어가고, 바로 옆(`idx` ± 1)에 선택된 범위가 있으면 하나로 합친다. 합친 범위도 위 나누기 규칙을 따른다.
- 직접 입력(REV-10, `v2-ManualInput`): 시트 위에 확대되는 원본, 아래 여러 줄 입력. "저장"은 앞뒤 공백을 지운 글이 1~`manualTextMaxLength`자일 때만 켜진다. 사진마다 `reviewManualTextsMax`개까지(다 차면 "직접 입력하기" 꺼짐). 줄로 보이고 체크를 풀면 빠진다.
- 남길 개수 = 선택 범위 수 + 직접 입력 수(P-REV-06).

**넘기기와 저장**

- 아래 버튼: "N개 남기고 다음 사진", 마지막 사진은 "N개 남기고 마치기". 0개여도 넘어간다. 앞 사진으로는 왼쪽에서 오른쪽으로 쓸어 넘긴다.
- 사진을 떠날 때(다음, 앞, 닫기, 마치기) 그 사진이 `ready`·`low_ocr`·`failed`이고 처음 받은 뒤 바뀐 것이 있으면 `PUT …/review/photos/{photoId} { selections, manualTexts, skipped }`. `pageNumber`는 보내지 않는다(쪽수는 PATCH로 따로 바로 보낸다).
  - 200 → 떠난다.
  - 연결 실패·5xx → 머물고 "저장하지 못했어요. 다시 해 주세요". 닫기였으면 "저장하지 않고 닫기"도 고를 수 있다.
  - 409 `SESSION_CLOSED` → 세션 화면을 닫고 서재(다른 기기에서 마침).
  - 409 `REVIEW_NOT_READY`·`INVALID_STATE`, 422 → 다시 불러온다.
- 닫기: 위 저장 뒤 세션 화면을 닫는다. 서재 "이어서 하기"에 남는다(REV-13).

**마치기** (REV-12·15)

- 꺼지는 때와 버튼 위 문구:
  - 이 세션 큐 `pendingCount` > 0 → "다 올라가면 마칠 수 있어요. 닫아도 이어서 하기에 남아요"
  - 서버 사진 중 `queued`·`processing`이 있음 → "소화가 끝나면 마칠 수 있어요"(시안 없음, 같은 자리)
  - 요청 중
- 누르면 지금 사진을 저장(위)한 뒤 `POST …/review/complete`, 헤더 `Idempotency-Key`. 키는 세션마다 처음 누를 때 만들어 `Photos/<userId>/sessions/<sessionId>.json`에 두고, 200을 받을 때까지 같은 키를 쓴다.
  - 200 → 키를 지우고 `next`가 `action`이면 `.action`, `summary`면 `.summary`.
  - 409 `REVIEW_NOT_READY` → 다시 불러온다. 409 `IDEMPOTENCY_IN_PROGRESS` → "잠시 뒤에 다시 해 주세요". 409 `INVALID_STATE` → 다시 불러온다.
  - 연결 실패 → "인터넷에 연결되어 있지 않아요", 같은 키로 다시.

**다시 찍기** (REV-08)

- S06 다시 찍기 모드로 연다. 확정하면 큐에 `replacesPhotoId`로 넣고 S08의 같은 자리로 돌아온다. 그 자리는 등록될 때까지 기기 썸네일과 "올리는 중", 그 뒤로는 서버 상태(소화 중 → 문장)다.

### 흐림 기준 (CAP-03, P-CAP-02) — 서버

- `chaekmeokja.policies.blur-warn-below`(기본 `0.3`, 임시 값)를 `PolicyProperties`·`application.yml`에 더하고, `/app-config` `policies.blurWarnBelow`(숫자)로 내보낸다.
- `docs/common/conventions.md` "GET /app-config" 예시, `docs/common/openapi.yaml`(서버 테스트의 쓰기 명령으로 다시 만든다), 그 사본 `ios/Packages/APIClient/Sources/APIClient/openapi.yaml`(`scripts/sync_openapi.sh`)을 같이 고친다.
- 앱의 `AppConfig` 모델(①)에 `blurWarnBelow`를 더한다.

### 정책

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-CAP-02 | 흐림 경고 기준 | `blurScore`가 `blurWarnBelow`(처음 0.3) 미만이면 경고. 점수는 위 "전처리" 4번 | 서버까지 가기 전에 바로 다시 찍게 한다. 값은 시험 촬영으로 다시 정한다(Deferred). 서버 설정이라 앱 심사 없이 바꾼다 |

나머지 정책(P-CAP-01·04·05·06, P-REV-01~07, P-SES-01·02)은 각 기준 폴더 그대로다.

### 같이 고칠 문서

- `ios/CLAUDE.md`: "아직 정하지 않은 것"의 두 줄(공유 상태, 업로드 큐)을 지운다(①이 공유 상태 줄을 지우면 남은 줄). "정한 것"에 업로드 큐 한 줄(`AppModel`의 `UploadQueue`, 사진마다 폴더, 백그라운드 PUT).
- `docs/common/screens.md`: "확실하지 않은 이동"의 "S08 다시 찍기 → S06" 줄을 지우고 독서 흐름 그림의 점선을 실선으로. S05 줄에 "닫기 없음".
- `docs/common/conventions.md`: 위 "흐림 기준".

### 이미 나간 앱

- 나간 앱이 없다. `/app-config` `policies`에 칸 하나를 더하는 것이라 깨지는 것이 없다.

## Decisions

- 업로드 큐는 사진마다 폴더(`photo.jpg` + `meta.json`, 임시 파일 뒤 이름 바꾸기)이고 폴더 목록이 곧 큐다. 버린 것: SwiftData와 파일 따로(행과 파일이 따로 쓰여 한쪽만 남을 수 있고, 백그라운드에서 깨운 앱이 저장소를 여는 규칙이 는다). 사람이 정함(R1) (위험: 작업유실)
- 기기 사진 파일 보호는 `completeUntilFirstUserAuthentication`, 백업 제외. 버린 것: `complete`(잠긴 동안 백그라운드 업로드가 파일을 못 읽음). 키체인 토큰과 같은 수준. 사람이 정함(R2) (위험: 데이터노출)
- `AuthEvent.loggedOut` 때 안 올라간 사진은 사용자별 폴더에 남겨 같은 사용자가 다시 로그인하면 이어 올린다. 다른 사용자는 읽지 않는다. 버린 것: 모두 지우기(토큰 만료로 사진을 잃음). 사람이 정함(R3) (위험: 데이터노출)
- 저장소 PUT만 백그라운드 `URLSession`으로 한다. 등록·완료 통보는 앱이 깨어 있을 때(앞, 연결 복구, 백그라운드 전송이 깨움) 부른다. 사람이 정함(Q2). 등록을 앱이 꺼진 동안 하는 백그라운드 작업(`BGTaskScheduler`)은 Deferred
- `review/complete` 키는 세션마다 디스크에 두고 200까지 같은 키, 마치기는 요청 중 꺼짐. 앱이 죽었다 다시 열어도 문장이 두 번 생기지 않는다(ADR 0010) (위험: 중복, 묻지 않음)
- 사진 키는 확정(썸네일이 사라짐) 때 만든다. 그 전의 다시 찍기는 기기 안에서 끝나 서버에 흔적이 없다 (위험: 중복, 묻지 않음)
- 큐의 같은 사진은 한 번에 한 단계만 돈다(actor 안의 진행 표시). 앞으로 옴과 연결 복구가 겹쳐도 같은 사진을 두 번 등록하지 않는다. 두 번 가도 같은 키라 서버는 같은 사진을 주지만, PUT이 둘 뜨는 것을 막는다 (위험: 동시성, 묻지 않음)
- 되짚어 보기 다시 부르기는 `pollAfterMs` 간격, `If-None-Match`, 화면이 안 보이면 멈춤 (위험: 자원소모, 묻지 않음)
- 갈 곳이 없는 사진(세션 없어짐, 마친 세션, 한도, 413·422)은 큐에서 지운다. 남겨 두면 영원히 다시 시도한다. 로그에는 에러 코드만 (위험: 작업유실, 묻지 않음)
- 흐림 기준은 서버 `/app-config` 칸으로 더한다. 사람이 정함(Q3). 칸 추가라 계약이 깨지지 않는다 (위험: 계약, 묻지 않음)
- 흐림 점수는 라플라시안 분산 `v / (v + 100)`. 100은 점수를 0~1로 펴는 계산 상수이고 정책 값은 기준(`blurWarnBelow`)이다. 서버는 0~1만 검사한다
- S05 시안의 닫기 버튼은 두지 않는다. SES-03(동작은 기능 명세)을 따르고 시안을 고치자고 알린다(Deferred)
- 책 고르기 시안의 "지난번 N쪽"은 책 응답에 없어 그리지 않는다(①과 같음)
- 열린 세션으로 가기는 서버에서 받은 `/library`만 본다. 캐시의 `openSession`은 6시간이 지나 닫혔을 수 있다
- 독서 끝 뒤 갈 곳은 서버 `status`와 기기 큐를 함께 본다. 오프라인에 찍어 서버가 0장으로 `done`을 줘도, 사진이 올라가면 서버가 `reviewing`으로 돌린다(CAP-05)
- 쪽수 고치기는 `PATCH /photos/{id}`로 바로 보낸다. PUT의 `pageNumber`는 쓰지 않는다. 분석 중인 사진에서도 고칠 수 있다
- 기기 큐에 없는 서버 `registered` 사진은 보이지 않고 마치기를 막지 않는다(review-look-back R3과 같다)
- 마치기를 "소화 중"에도 끈다. 서버가 어차피 `409 REVIEW_NOT_READY`를 준다. 문구 "소화가 끝나면 마칠 수 있어요"는 시안에 없어 `v2-ReviewUpload`의 같은 자리에 둔다
- 기능 ID는 서버 기능 ID(SES, CAP, REV, LIB)를 쓰고 새 IOS ID를 만들지 않는다. ④·⑤ 폴더와 번호가 겹치지 않는다
- Dependencies: none (AVFoundation, Vision, CoreImage, Accelerate, Network는 시스템 프레임워크)

<!-- 읽음: ① ios-start-library intent·spec·plan(브랜치 work/2026-11-08-ios-start-library/docs), session-reading intent·spec·report Changes, photo-capture intent·spec·report Changes·Risk decisions, review-look-back intent·spec·report Changes, 옛 session-capture·review spec 요구사항과 화면 규칙(#168 직전), book-library spec GET /books·BOOK_DUPLICATE details, conventions.md GET /app-config, screens.md 전체, ios/CLAUDE.md, risk.md, testing.md iOS 절, ios-components intent·report Changes, ios-api-client spec(키체인 접근성)·report Changes, APIService.swift, AppConfigResponse.java·application.yml policies, docs/common/openapi.yaml 경로 목록, ADR 0011~0013 상태, 캔버스 보드 13장(버전 1794114384-b0db) -->

## Verify

모두 Swift Testing, 가짜 API·카메라·문서 인식·백그라운드 전송·시계로 본다. 서버 줄(V60)만 서버 테스트다.

- 책 고르기 (SES-01)
  - V1 (SES-01) 읽는 책 3권(첫 책 `lastReadAt` 있음), `finishedBookCount` 4 → "마지막으로 읽은 책" 1권, "읽는 중" 2권, "다 읽은 책 4권" 접힘, "새 책 추가". 대조군: 첫 책 `lastReadAt` null → "마지막으로 읽은 책" 칸 없음, "읽는 중" 3권
  - V2 (SES-01) 서재 `readingBookTotal` 0, `finishedBookCount` 0에서 독서 시작 → 책 고르기 없이 S04 시작 모드. 대조군: `finishedBookCount` 1 → 책 고르기 시트
  - V3 (SES-01) 책을 누름 → `POST /sessions` 본문 `bookId`가 그 책, 201 → 시트 닫힘, 세션 화면 `.reading(새 ID)`
  - V4 (SES-01) 응답 전 다른 책을 또 누름 → `POST /sessions` 1번. 대조군: 첫 응답 연결 실패 뒤 다시 누름 → 합 2번
  - V5 (SES-01) 409 `SESSION_ALREADY_OPEN` `details.sessionId` "se_a" → `.reading("se_a")` / 404 → "책을 찾지 못했어요", `GET /books` 1번 더. 대조군: 500 → 시트 그대로, "잠시 뒤에 다시 해 주세요", `GET /books` 더 부르지 않음
  - V6 (SES-01) 다 읽은 책 펼침 → `GET /books?status=finished&limit=20` 1번, 끝에 닿고 `nextCursor` "c1" → `cursor=c1` 1번 더. 대조군: 펼치지 않음 → 0번
- S04 시작 모드 (SES-01, LIB-03)
  - V7 (SES-01) 시작 모드에서 추가 201(`bk_n`) → `POST /sessions` 본문 `bookId` "bk_n", 201 → `.reading`. 대조군: 보통 모드에서 201 → `POST /sessions` 0번
  - V8 (LIB-03) 409 `BOOK_DUPLICATE` `details.bookId` "bk_d" → "그 책으로 독서 시작" 보임, 누름 → `POST /sessions` 본문 `bookId` "bk_d". 대조군: 422 → 그 버튼 없음
- 열린 세션 (SES-01)
  - V9 (SES-01) `GET /library` 200에 `openSession.id` "se_o" → `.reading("se_o")` / `openSession` null → 세션 화면 없음
  - V10 (SES-01) 연결 실패라 캐시를 보이는데 캐시에 `openSession`이 있음 → 세션 화면 없음
  - V11 (SES-01) 세션 화면이 이미 `.review("se_r")`로 떠 있는데 `GET /library`에 `openSession` "se_o" → 그대로 `.review("se_r")`
  - V12 (REV-13) `pending`의 review 줄(`sessionId` "se_p")을 누름 → `.review("se_p")`. 대조군: action 줄 → 세션 화면 없음
- S05 (SES-02·03)
  - V13 (SES-02) 고정 시계 `startedAt` + 47분 18초 → "47:18" / + 1시간 2분 3초 → "1:02:03"
  - V14 (SES-02) 서버 `photoCount` 2, 이 세션 큐에 미등록 1장, 다른 세션 큐에 미등록 1장 → "사진 3장". 촬영 확정 1번 → "사진 4장"
  - V15 (SES-03) 들어올 때 `GET /sessions` `status` `reviewing` → `.review` / `done`이고 큐 비어 있음 → `.summary` / `done`이고 이 세션 큐에 1장 → `.review` / `open` → S05
  - V16 (SES-03) 독서 끝을 시계 10:00:00에 누름 → `POST …/end` 본문 `endedAt` "…T10:00:00Z". 응답 `reviewing` → `.review` / `done`, 큐 빔 → `.summary` / `done`, 이 세션 큐 1장 → `.review`
  - V17 (SES-03) 10:00에 누른 독서 끝이 연결 실패, 10:05에 다시 해 보기 → 두 번째 본문 `endedAt`도 10:00. 대조군: 응답 전 두 번 누름 → `POST …/end` 1번
  - V18 (SES-03) S05 화면 → 닫기·뒤로 버튼 없음, 나가는 동작은 독서 끝뿐
- S06 (CAP-01·02·03, P-CAP-04)
  - V19 (CAP-01) 카메라 권한 거절 → `v2-CameraDenied`, "설정 열기" → 연 주소가 앱 설정 주소. 대조군: 허용 → 미리 보기
  - V20 (CAP-01) 셔터, 흐림 점수 0.8, `blurWarnBelow` 0.3, `thumbnailSeconds` 2.5 → 썸네일 카드. 시계 2.4초 → 큐 0장 / 2.5초 → 큐 1장(`captured`), S05로 돌아감
  - V21 (CAP-02) 썸네일 카드에서 다시 찍기 → 큐 0장, 사진 파일 없음, 서버 호출 0번. 대조군: 카드가 떠 있을 때 셔터 → 앞 사진 큐에 1장, 새 썸네일 카드
  - V22 (CAP-03) 흐림 점수 0.29 → 흐림 카드, 셔터 꺼짐 / 0.3 → 썸네일 카드. 흐림 카드 "그대로 쓰기" → 큐 1장, `blurScore` 0.29 / "다시 찍기" → 큐 0장
  - V23 (CAP-03) `blurWarnBelow`를 app-config에서 0.5로 받음 → 점수 0.45가 흐림 카드. 대조군: 0.3 → 썸네일 카드
  - V24 (P-CAP-04) `maxPhotosPerSession` 3, S05 사진 수 3 → 셔터가 `v2-PhotoLimit`, 문구의 숫자 "3장", 큐 그대로. "독서 끝" → `POST …/end` 1번. 대조군: 사진 수 2 → 찍힘
  - V25 (P-CAP-04) 다시 찍기 모드, 사진 수 3, 한도 3 → 찍힘, 큐 항목 `replacesPhotoId`가 넘긴 ID, `shotOrder`가 넘긴 값. 확정 → S08로 돌아감
- 전처리 (CAP-04, P-CAP-05)
  - V26 (CAP-04) 4032×3024 HEIC 시험 이미지(문서 인식이 모서리를 줌) → `photo.jpg`가 JPEG, 긴 변 2048. 대조군: 1000×800 → 1000×800 그대로 / 문서 인식 실패 → 원본 비율 그대로
  - V27 (CAP-04) 선명한 시험 이미지 점수 > 흐리게 한(가우시안) 같은 이미지 점수, 둘 다 0~1
  - V28 (P-CAP-05) 촬영 확정 → 사진 보관함 접근 API 호출 0번(가짜 보관함), Info.plist에 사진 보관함 권한 키 없음
- 업로드 큐 (CAP-04·05, P-CAP-03)
  - V29 (CAP-04) 확정 1장 → 등록 본문 `shotOrder`·`byteSize`·`blurScore`·`contentType` "image/jpeg", 헤더 `Idempotency-Key` = meta `key`. 201 → 백그라운드 전송에 PUT 1건(받은 `uploadUrl`, `uploadHeaders`, 그 파일). 전송 끝 → `uploaded` 호출 1번, 202 → `state` `uploaded`
  - V30 (CAP-05) 등록이 연결 실패 → `captured`에 머묾. 연결 복구 알림 → 같은 `Idempotency-Key`로 등록 1번 더. 대조군: 다른 사진 → 다른 키
  - V31 (CAP-05) PUT 실패(403) → 같은 키로 등록 1번 더, 새 주소로 PUT 1건 더 / 완료 통보 409 `UPLOAD_NOT_FOUND` → 등록부터 다시
  - V32 (CAP-05) 큐 3장(`captured`, `registered`, `put`)을 남기고 `UploadQueue`를 새로 만듦(앱 다시 열기) → 셋 다 이어서 각자 다음 단계 1번씩
  - V33 (CAP-05) 앞으로 옴과 연결 복구 알림이 동시에 → 같은 사진의 등록 1번, PUT 1건. 대조군: 두 장이면 등록 2번
  - V34 (CAP-05) 등록 409 `SESSION_CLOSED` / 404 / 409 `INVALID_STATE` / 413 / 422 → 큐에서 지워짐, 폴더 없음, 다시 시도 0번. 대조군: 500 → `captured`에 머묾
  - V35 (P-CAP-04) 등록 409 `PHOTO_LIMIT_REACHED`, S05가 보이는 중 → 큐에서 지워짐, `v2-PhotoLimit` 보임
  - V36 (CAP-04) `meta.json` 없이 `photo.jpg`만 있는 폴더, `photo.jpg` 없이 쓰다 만 임시 파일 → 큐를 만들 때 둘 다 지워짐, 큐 0장. 대조군: 둘 다 있는 폴더 → 큐 1장
  - V37 (CAP-04) 큐 폴더와 파일 → 파일 보호 `completeUntilFirstUserAuthentication`, 백업 제외 속성 켜짐
  - V38 (CAP-05) 세션 json `nextShotOrder` 3, S05에 들어올 때 서버 `photoCount` 5 → 다음 사진 `shotOrder` 6 / 서버 `photoCount` 1 → 3
- 기기 사진 지우기 (P-CAP-06)
  - V39 (P-CAP-06) `localPhotoCacheDays` 30, `uploaded` 31일 전·29일 전, `captured`·`registered`·`put` 40일 전, `uploaded` 정확히 30일 전 → 앞으로 옴 뒤 31일 전만 지워짐
  - V40 (P-CAP-06) `localPhotoCacheMB` 1, `uploaded` 600KB 두 장(오래된 것 A) → A만 지워짐. 대조군: 500KB 두 장 → 둘 다 남음
  - V41 (P-CAP-06) 다시 찍기로 넣은 사진이 등록 201 → `replacesPhotoId` 사진의 캐시 파일 없음. 대조군: 등록 전 → 그대로
  - V42 (CAP-05) 사용자 A의 큐 `captured` 1장·`uploaded` 1장에서 `AuthEvent.loggedOut` → `captured` 남음, `uploaded` 지워짐. 사용자 B로 로그인 → 큐 0장, A 폴더 그대로, 등록 0번. 다시 A로 로그인 → 등록 1번
  - V43 (CAP-05) 사용자가 한 로그아웃(큐 빔) → A 폴더 없음. `removeAll()`을 `captured` 1장이 있을 때 부름 → A 폴더 없음, `pendingCount` 0, 등록 0번
  - V44 (CAP-05) `pendingCount` → `captured`·`registered`·`put` 수, `uploaded`는 세지 않음
- S08 불러오기 (REV-01·15)
  - V45 (REV-01) 사진 4장(`ready`, `low_ocr`, `processing`, `registered`), 이 세션 큐 빔 → 넘겨 볼 사진 3장(`shotOrder` 순), "1 / 3", "소화 중" "3장 중 2장", 업로드 띠 없음, 마치기 꺼짐("소화가 끝나면 마칠 수 있어요"). 대조군: 다시 부른 응답에서 `processing`이 `ready` → "소화 중" 띠 없음, 마치기 켜짐
  - V46 (REV-15) 이 세션 큐에 `put` 1장 → "1장 올리는 중", 마치기 꺼짐("다 올라가면 마칠 수 있어요. 닫아도 이어서 하기에 남아요"). 대조군: 다른 세션 큐에만 1장 → 띠 없음, 마치기 켜짐
  - V47 (REV-01) `pollAfterMs` 2000 → 2초 뒤 `If-None-Match`가 받은 `ETag`인 요청 1번. 304 → 화면 그대로. 대조군: `pollAfterMs` null → 다시 부르지 않음 / 화면이 사라짐 → 다시 부르지 않음 / 앱이 뒤로 감 → 0번, 앞으로 옴 → 바로 1번
  - V48 (REV-01) 연결 실패 → "연결되면 되짚어 볼 수 있어요" / 500 → "불러오지 못했어요"와 다시 해 보기
- 선택 규칙 (REV-02~06·14)
  - V49 (REV-02) `draft` null, `marked` [3,4]·[7,7], `recommended` [5,5] → 처음 선택 {[3,4], [7,7]}, 버튼 "2개 남기고 다음 사진". 대조군: `draft.selections` [[5,5]] → 처음 선택 {[5,5]}
  - V50 (REV-06) `marked` 빔, `recommended` 2개 → "이 페이지의 핵심 문장" 큰 카드 2장, 선택 0. 대조군: `marked` 있음 → "추천 문장" 칸
  - V51 (REV-04) [3,4] 나누기 → {[3,3], [4,4]} 모두 선택. [3,5]에서 4와 5 사이 고르고 완료 → {[3,4], [5,5]}
  - V52 (REV-05) [3,4]를 나눈 뒤 다시 합치기 → {[3,4]}. 대조군: 나눈 뒤 다음 사진, 다시 돌아옴 → {[3,3], [4,4]}, 합치기 버튼 없음
  - V53 (REV-14) 다른 문장 펼침 → `GET /photos/{id}/sentences` 1번. 선택 {[3,4]}에서 5를 누름 → {[3,5]} / 9를 누름 → {[3,4], [9,9]} / 4를 누름 → {} / 2를 누름 → {[2,4]}. {[3,4], [6,7]}에서 5를 누름 → {[3,7]}. 대조군: 펼치지 않음 → 0번
  - V54 (REV-10) 직접 입력 "  [문장]  " 저장 → 직접 입력 ["[문장]"], 버튼 "1개 남기고 …". 공백만 → 저장 꺼짐 / `manualTextMaxLength` 5에서 6자 → 꺼짐 / `reviewManualTextsMax` 2개 찬 뒤 → "직접 입력하기" 꺼짐
- 저장과 마치기 (REV-08·12·13, CAP-06)
  - V55 (REV-13) 선택을 바꾸고 다음 → `PUT …/review/photos/{photoId}` 본문 `selections`·`manualTexts`·`skipped: false`, `pageNumber` 키 없음. 대조군: 바꾸지 않고 다음 → PUT 0번
  - V56 (REV-08) `low_ocr` 사진에서 건너뛰기 → PUT 본문 `skipped: true`, `selections` [], 다음 사진으로
  - V57 (REV-13) PUT 연결 실패 → 같은 사진에 머묾, 문구 "저장하지 못했어요. 다시 해 주세요". 닫기에서 실패 → "저장하지 않고 닫기"를 고르면 세션 화면 닫힘 / PUT 409 `SESSION_CLOSED` → 세션 화면 닫힘
  - V58 (REV-12) 마지막 사진에서 마치기 → 그 사진 PUT 뒤 `POST …/review/complete` 1번, 헤더 키가 세션 json의 키. 200 `next` `action` → `.action`, 세션 json의 키 없음 / `next` `summary` → `.summary`
  - V59 (REV-12) 완료 연결 실패 뒤 `ReviewModel`을 새로 만들어(앱 다시 열기) 다시 마치기 → 같은 키. 대조군: 200을 받은 뒤 다른 세션 마치기 → 다른 키 / 응답 전 두 번 누름 → 완료 1번
  - V61 (REV-12) 완료 409 `IDEMPOTENCY_IN_PROGRESS` → "잠시 뒤에 다시 해 주세요", 키 그대로 / 409 `REVIEW_NOT_READY` → `GET …/review` 1번 더
  - V62 (CAP-06) 사진 카드 → 쪽수 고치기 "158" → `PATCH /photos/{id}` 본문 `pageNumber` 158, 카드 "158쪽" / 비움 → `pageNumber` null. 대조군: "0", "10000" → 저장 꺼짐
  - V63 (REV-07) 원본 보기: 기기 캐시에 그 `photoId` 있음 → `GET /photos/{id}/image` 0번 / 없음 → 1번
  - V64 (REV-08) `low_ocr` 사진에서 다시 찍기 → S06 다시 찍기 모드(`replacesPhotoId`, 그 `shotOrder`), 확정 → S08 같은 자리에 기기 썸네일과 "올리는 중", 큐 1장
- 더 본 것
  - V66 (SES-02) 시계 `startedAt` + 10분에 `ReadingModel`을 새로 만듦 → "10:00". 앱이 뒤로 갔다가 + 25분에 앞으로 옴 → "25:00". 대조군: 모델을 + 5분에 만들고 시계 + 10분 → "10:00"(모델 만든 시각이 아니라 `startedAt` 기준)
  - V67 (CAP-04) `put` 단계에서 `UploadQueue`를 새로 만든 뒤 가짜 백그라운드 전송이 끝을 알림 → `uploaded` 호출 1번, `state` `uploaded`. 대조군: 실패를 알림 → `uploaded` 0번, 같은 키로 등록 1번
  - V68 (CAP-05) 독서 끝(200 `done`) 뒤 큐의 `captured` 1장 → 등록 경로의 `sessionId`가 그 세션, 201 → `registered`
  - V69 (CAP-05) 완료 통보 409 `INVALID_STATE` / 404 → 큐에서 지워짐, 폴더 없음, 다시 시도 0번. 대조군: 409 `UPLOAD_NOT_FOUND` → 같은 키로 등록 1번
  - V70 (CAP-05) 등록이 500, 트리거 1번 → 그 사진 등록 시도 1번(되풀이 없음). 대조군: 연결 복구 알림 → 1번 더
  - V71 (CAP-04) 연결 없음에서 셔터와 확정 → 썸네일 카드, 큐 1장(`captured`), S05 사진 수 1 늘어남. 대조군: 연결 복구 알림 → 등록 1번
  - V72 (P-CAP-01) `thumbnailSeconds`를 4로 받음 → 3.9초 큐 0장 / 4.0초 큐 1장
  - V73 (REV-12) 세션 json이 깨진 JSON → 지워짐, 다음 `shotOrder`가 서버 `photoCount` + 1, 마치기 → 새 키로 완료 1번. 대조군: 정상 json → 그 키
  - V74 (SES-03) 독서 끝 404 → 세션 화면 닫힘, 서재에 "독서를 찾지 못했어요"
  - V75 (REV-13) PUT 409 `REVIEW_NOT_READY` / 409 `INVALID_STATE` / 422 → `GET …/review` 1번 더, 같은 사진에 머묾. 대조군: 200 → 다음 사진, `GET` 더 부르지 않음
  - V76 (REV-13) 선택을 바꾸고 닫기 → PUT 1번(바꾼 `selections`) 뒤 세션 화면 닫힘. 대조군: 바꾸지 않고 닫기 → PUT 0번, 닫힘
  - V77 (SES-01) 읽는 중 목록 끝에 닿고 `nextCursor` "c2" → `GET /books?status=reading&cursor=c2` 1번. 대조군: `nextCursor` null → 0번
  - V78 (SES-01) 세션 화면을 닫은 뒤 앞으로 옴으로 받은 `GET /library`의 `openSession` "se_o" → `.reading("se_o")`. `presentSession(.reading("se_a"))` 두 번 → 세션 화면 1개. 대조군: 닫은 뒤 다시 → 열림
  - V79 (SES-03) `.action`·`.summary` 임시 화면의 "서재로 돌아가기" → 세션 화면 닫힘, `GET /library` 1번 더
- 서버 (CAP-03)
  - V60 (CAP-03) 서버 `GET /app-config` → `policies.blurWarnBelow`가 설정 값(테스트 설정 0.42면 0.42). 대조군: 설정 없음 → 0.3. `docs/common/openapi.yaml`에 그 칸이 있고 iOS 사본과 바이트가 같다(기존 openapi 검사)
- 로그
  - V65 (CAP-04·REV-12) V29·V34·V58 시나리오 뒤 큐와 화면 모델의 로그·오류 값 `String(describing:)` → 문장 본문, 직접 입력 글, `uploadUrl`의 서명 쿼리, 토큰을 포함하지 않는다. 대조군: V34 뒤 로그에 에러 코드 "SESSION_CLOSED"는 있다

## Deferred

- 흐림 기준값을 시험 촬영으로 다시 정하기: 지금 0.3은 임시 값
- 앱이 꺼진 동안 등록·완료 통보를 하는 백그라운드 작업(`BGTaskScheduler`): 실제로 늦게 올라가는 것이 보이면
- 다른 사용자가 같은 기기로 로그인할 때 앞 사용자의 남은 폴더 지우기: 지금은 남겨 둔다(R3)
- 책을 지울 때 그 책의 기기 사진 지우기(P-CAP-06 "책 삭제"): ⑤ S15가 `UploadQueue`에 세션 단위 지우기를 부른다
- 로그아웃 막기 화면(SET-04): ⑤가 `pendingCount`를 쓴다
- S10·S11 화면과 서재 이어서 하기의 해보기 줄: ③(SEO-51)
- 캔버스 고치기: `v2-Reading`의 닫기 버튼 지우기, `v2-BookPicker`의 "지난번 N쪽" 지우기(또는 서버에 쪽수 칸을 더하는 새 폴더), 마치기 잠김 "소화가 끝나면 마칠 수 있어요" 상태
- 실제 카메라, 문서 인식, 백그라운드 전송이 앱을 깨우는 것은 기기에서 사람이 확인한다. 테스트는 가짜로 본다
- 되짚어 보기 화면 지표(펼침 비율, 해제율): 앱 이벤트 API가 생기면
