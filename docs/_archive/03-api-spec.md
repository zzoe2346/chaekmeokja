# 책먹자 API 명세

Oct 24, 2026 · @SeongHun

책먹자 iOS 앱이 Spring 서버와 주고받는 REST API의 MVP 범위입니다. 각 엔드포인트에는 기능 명세의 ID(SES-01, REV-14 등)와 정책 ID(P-)를 달아, 어느 요구사항을 위한 것인지 추적할 수 있게 했습니다. 개발을 시작하면 이 문서를 OpenAPI 3.1 파일로 옮기고, 그때부터는 코드의 OpenAPI가 기준이 됩니다.

## 공통 규칙

| 항목 | 규칙 |
| --- | --- |
| 기본 주소 | `https://api.chaekmeokja.app/v1` (경로에 버전, 호환되지 않는 변경만 `v2`) |
| 인증 | `Authorization: Bearer <access token>`. 액세스 토큰 JWT 1시간, 리프레시 토큰 30일(쓸 때마다 교체, P-AUTH-01). 인증이 필요 없는 건 로그인·갱신뿐 |
| 형식 | 요청·응답 모두 JSON, 필드는 camelCase. 사진 파일만 객체 저장소로 직접 올린다 |
| 성공 응답 | 본문에 리소스를 그대로 담는다(감싸는 `data` 없음). 목록은 `{ "items": [...], "nextCursor": "..." }` |
| 에러 응답 | HTTP 상태 코드 + `{ "code": "SESSION_ALREADY_OPEN", "message": "이미 읽고 있는 책이 있어요", "details": {...} }`. `message`는 화면에 바로 띄울 수 있는 문장, 분기는 `code`로 한다 |
| 페이지네이션 | 커서 방식. `?cursor=...&limit=20`(최대 50). 마지막 페이지면 `nextCursor: null` |
| 멱등성 | 생성 요청(사진 등록, 되짚어 보기 완료, 이벤트)은 `Idempotency-Key` 헤더(클라이언트 UUID)를 받는다. 같은 키로 24시간 안에 다시 오면 첫 응답을 그대로 돌려준다(P-CAP-03) |
| ID | 외부에 노출하는 ID는 문자열(`bk_8f3k...`처럼 종류 접두어 + 임의값). DB의 bigint는 드러내지 않는다 |
| 시간 | ISO 8601, UTC(`2026-10-24T01:14:00Z`). 알림 시각처럼 사용자 현지 시각이 필요한 것만 `"21:00"` + `timeZone: "Asia/Seoul"` |
| 부분 수정 | `PATCH`는 보낸 필드만 바꾼다 |
| 요청 제한 | 사용자당 분당 120회. LLM을 부르는 요청은 따로 제한(P-ACT-02). 넘으면 `429` + `Retry-After` |

## 엔드포인트 한눈에 보기

엔드포인트는 42개이고, 표에서는 짝이 되는 두 개를 한 줄로 묶은 곳이 있습니다. 자세한 요청·응답은 아래 각 섹션에 있습니다.

| 영역 | 메서드 | 경로 | 하는 일 | 관련 ID |
| --- | --- | --- | --- | --- |
| 인증 | POST | `/auth/{provider}/login` | 소셜 로그인(apple·kakao·google·naver), 첫 로그인이면 가입 | AUTH-01 |
| 인증 | POST | `/auth/link` | 같은 이메일의 다른 공급자를 기존 계정에 연결 | AUTH-03 |
| 인증 | POST | `/auth/refresh` | 토큰 갱신 | AUTH-02 |
| 인증 | POST | `/auth/logout` | 로그아웃, 리프레시 토큰 폐기 | SET-04 |
| 계정 | GET | `/me` | 내 정보와 연결된 공급자, 설정 | SET-03 |
| 계정 | PATCH | `/me/settings` | 복습 알림 켜기·시간, 미리보기 숨김, 시간대 | SET-01, SET-02, ACT-06 |
| 계정 | DELETE | `/me` | 계정 삭제 | SET-05 |
| 계정 | PUT | `/me/devices/{deviceId}` | 푸시 토큰 등록·갱신 | RVW-01 |
| 계정 | DELETE | `/me/devices/{deviceId}` | 푸시 토큰 해제 | SET-04 |
| 서재 | GET | `/library` | 서재 홈 한 번에: 진행 중 세션, 읽는 책, 오늘의 복습, 최근 문장 | LIB-01, RVW-04 |
| 책 | GET | `/books` | 책 목록(`?status=reading\|finished`) | LIB-01 |
| 책 | POST | `/books` | 책 추가 | LIB-03 |
| 책 | GET | `/books/{bookId}` | 책 상세: 세션 목록, 문장 수, 해보기 수 | LIB-04 |
| 책 | PATCH | `/books/{bookId}` | 제목·저자 수정, 다 읽음 표시 | LIB-05 |
| 책 | DELETE | `/books/{bookId}` | 책과 그 사진·문장·해보기 삭제 | LIB-05 |
| 세션 | POST | `/sessions` | 독서 시작 | SES-01 |
| 세션 | GET | `/sessions/{sessionId}` | 세션 상태, 사진 수, 읽은 시간 | SES-02 |
| 세션 | POST | `/sessions/{sessionId}/end` | 독서 끝 | SES-03 |
| 사진 | POST | `/sessions/{sessionId}/photos` | 사진 등록 + 업로드 URL 발급(다시 찍기면 교체) | CAP-01, CAP-04, CAP-06, REV-08 |
| 사진 | POST | `/photos/{photoId}/uploaded` | 업로드 완료 통보 → 분석 작업 등록 | CAP-04, CAP-05 |
| 되짚어 보기 | GET | `/sessions/{sessionId}/review` | 사진별 표시한 문장·추천 문장·처리 상태 | REV-01\~03, REV-06, REV-08 |
| 되짚어 보기 | GET | `/photos/{photoId}/sentences` | 이 페이지의 다른 문장(페이지 전체 문장) | REV-14 |
| 되짚어 보기 | GET | `/photos/{photoId}/image` | 원본 사진 보기용 URL | REV-07, REV-10 |
| 되짚어 보기 | PUT | `/sessions/{sessionId}/review/photos/{photoId}` | 사진 한 장의 선택·직접 입력·건너뛰기 임시 저장 | REV-02\~05, REV-10, REV-13 |
| 되짚어 보기 | POST | `/sessions/{sessionId}/review/complete` | 되짚어 보기 마침 → 문장 확정 | REV-12 |
| 해보기 | POST | `/sessions/{sessionId}/action-suggestion`s | 오늘 해볼 것 최대 3개 받기(이미 있으면 그대로) | ACT-01, ACT-04 |
| 해보기 | POST | `/sessions/{sessionId}/action-suggestions/regenerate` | 다시 제안받기(고르지 않은 것만 교체) | ACT-02 |
| 해보기 | POST | `/sessions/{sessionId}/action-suggestions/finish` | 고른 것 저장(문구 고쳐서 가능), 0개면 넘기기 | ACT-02, ACT-03 |
| 해보기 | GET | `/sessions/{sessionId}/summary` | 완료 요약 | ACT-05 |
| 해보기 | GET | `/actions` | 해볼 것 / 해본 것 목록(`?status=todo\|done`) | MY-06 |
| 해보기 | GET | `/actions/{actionId}` | 해보기 상세와 출처 문장 | MY-07 |
| 해보기 | PATCH | `/actions/{actionId}` | 문구 수정, 완료·되돌리기 | MY-06, MY-08 |
| 해보기 | DELETE / POST | `/actions/{actionId}`, `/actions/{actionId}/restore` | 삭제와 실행 취소 | MY-09 |
| 문장 | GET | `/highlights` | 내 문장 목록·검색(`?bookId&tag&q`) | MY-01, MY-02 |
| 문장 | GET | `/highlights/{highlightId}` | 문장 상세 | MY-03 |
| 문장 | GET | `/highlights/{highlightId}/similar` | 비슷한 문장 | MY-04 |
| 문장 | PATCH / DELETE | `/highlights/{highlightId}` | 글자 고치기·태그, 삭제 | MY-05 |
| 복습 | POST | `/reviews/{reviewId}/answer` | 복습 카드 응답 | RVW-03 |
| 이벤트 | POST | `/events` | 클라이언트 이벤트 묶음 전송 | 성공 지표 문서 |
| 앱 | GET | `/app-config` | 최소 지원 앱 버전과 정책 값(인증 없음) | 정책 표 전체 |

## 인증과 계정

### POST /auth/{provider}/login

앱이 각 공급자 SDK로 받은 토큰을 보내면, 서버가 공급자에 검증한 뒤 책먹자 토큰을 돌려줍니다. 애플은 `identityToken`(JWT)과 `authorizationCode`, 카카오·네이버는 `accessToken`, 구글은 `idToken`을 보냅니다. 애플의 `authorizationCode`는 계정 삭제 때 토큰 해지에 쓰려고 서버가 보관합니다(SET-05).

```json
// 요청
{ "token": "eyJraWQiOi...", "authorizationCode": "c1a2...", "nonce": "9f2c..." }

// 200 응답
{
  "accessToken": "eyJ...", "refreshToken": "rt_...", "expiresIn": 3600,
  "isNewUser": true,
  "user": { "id": "us_4kd9...", "providers": ["apple"], "emailMasked": "tj***@icloud.com" }
}
```

- 처음 로그인이면 계정을 만들고 `isNewUser: true`. 앱은 온보딩 없이 서재로 간다.
- 같은 이메일로 다른 공급자 계정이 이미 있으면 `409 ACCOUNT_EXISTS` + `details: { "existingProvider": "kakao", "linkToken": "lk_..." }`. `linkToken`은 10분 유효.
- 공급자 토큰 검증 실패는 `401 PROVIDER_TOKEN_INVALID`.

### POST /auth/link

`{ "linkToken": "lk_...", "existingProviderToken": "..." }`. 기존 공급자로 한 번 더 로그인해 본인임을 확인한 뒤 새 공급자를 같은 계정에 붙입니다. 응답은 login과 같습니다. 이메일만 같다고 묻지 않고 붙이지 않는 것은 계정 탈취를 막기 위해서입니다.

### POST /auth/refresh · POST /auth/logout

- refresh: `{ "refreshToken": "rt_..." }` → 새 액세스·리프레시 토큰. 쓴 리프레시 토큰은 즉시 폐기하고, 폐기된 토큰이 다시 오면 그 계정의 토큰을 모두 끊는다(탈취 감지). 실패는 `401 REFRESH_TOKEN_INVALID` → 앱은 로그인 화면으로.
- logout: 리프레시 토큰을 폐기하고 `204`. 앱은 이 전에 `DELETE /me/devices/{deviceId}`를 부른다.

### GET /me · PATCH /me/settings

```json
// GET /me 200
{
  "id": "us_4kd9...", "providers": ["apple", "kakao"], "emailMasked": "tj***@icloud.com",
  "settings": { "reviewEnabled": true, "reviewTime": "21:00", "timeZone": "Asia/Seoul", "hidePreview": false },
  "onboarding": { "notificationAsked": true }
}

// PATCH /me/settings 요청(보낸 필드만 바뀜)
{ "reviewTime": "08:30", "hidePreview": true }
```

- `reviewTime`은 30분 단위. 처음 완료 요약에서 알림을 물어본 뒤에는 `notificationAsked: true`로 바꿔 다시 묻지 않는다(ACT-06).

### DELETE /me

`{ "confirm": "DELETE" }`를 받아야 지운다. 즉시 모든 토큰을 폐기하고 `202`를 돌려주며, 사진·문장·해보기·이벤트의 완전 삭제는 뒤에서 7일 안에 끝낸다. 애플 계정이 연결돼 있으면 애플 토큰 해지 API도 부른다(P-DATA-01).

### PUT /me/devices/{deviceId} · DELETE

`deviceId`는 앱이 처음 설치 때 만든 UUID. `{ "platform": "ios", "pushToken": "a1b2...", "appVersion": "1.0.0" }`. 토큰이 바뀌면 같은 경로로 다시 보낸다(덮어쓰기).

### GET /app-config

인증 없이 부른다. 앱을 열 때 가장 먼저 한 번 부르고, 응답은 기기에 캐시해 두었다가 실패하면 마지막 값을 쓴다. 정책 값을 바꿀 때 앱 심사 없이 서버에서만 바꾼다.

```json
{
  "minSupportedVersion": "1.0.0", "latestVersion": "1.0.3", "updateMessage": null,
  "policies": {
    "maxPhotosPerSession": 50, "thumbnailSeconds": 2.5, "maxActionSuggestions": 3, "maxRegenerations": 3,
    "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
    "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500
  }
}
```

앱 버전이 `minSupportedVersion`보다 낮으면 업데이트 화면만 보여 준다. 값은 정책 표(P-)와 같아야 하고, 서버도 같은 설정에서 읽어 검증에 쓴다.

## 서재와 책

### GET /library

서재 화면을 한 번의 요청으로 그릴 수 있게 묶어 돌려줍니다. 앱을 열 때마다 부르는 요청이라 가장 가벼워야 합니다.

```json
{
  "openSession": { "id": "se_7h2m...", "bookId": "bk_8f3k...", "startedAt": "2026-10-24T00:10:00Z", "photoCount": 3 },
  "pendingReview": { "sessionId": "se_6a1p...", "bookTitle": "[책 제목]", "photoCount": 4 },
  "readingBooks": [
    { "id": "bk_8f3k...", "title": "[책 제목]", "author": "[저자]", "lastPage": 132, "highlightCount": 12, "lastReadAt": "2026-10-23T12:40:00Z" }
  ],
  "todayReview": { "reviewId": "rv_2c9...", "highlight": { "id": "hl_...", "text": "질문은 답보다 오래 남는다", "bookTitle": "[책 제목]", "page": 132, "savedAt": "2026-10-21T13:02:00Z" } },
  "recentHighlights": [ { "id": "hl_...", "text": "습관은 의지보다 환경이 만든다" } ]
}
```

- `openSession`이 있으면 "이어서 읽기"(SES-01), `pendingReview`가 있으면 끝내지 않은 되짚어 보기를 이어서 할 수 있게 보여 준다(SES-04, REV-13). 없으면 `null`.
- `readingBooks`가 비면 앱은 "첫 책을 추가해 보세요"를 보여 준다. `todayReview`는 남긴 문장이 없으면 `null`이고, 알림 설정과 상관없이 내려준다(RVW-04).
- `todayReview`는 하루에 하나로 고정된다. 푸시에 담긴 문장과 같은 것을 준다(P-RVW-03).

### POST /books

`{ "title": "[책 제목]", "author": "[저자]" }` → `201` + 책. 제목은 1\~100자 필수, 저자는 선택. 앞뒤 공백과 대소문자를 무시하고 제목·저자가 같은 책이 있으면 `409 BOOK_DUPLICATE` + `details: { "bookId": "bk_..." }`. 앱은 그 책으로 이동한다(LIB-03).

### GET /books · GET /books/{bookId}

- 목록: `?status=reading|finished`, 마지막으로 읽은 순서, 커서 페이지.
- 상세: 책 정보 + `sessions`(날짜, 읽은 분, 남긴 개수) + `highlightCount`, `actionCount`. 문장과 해보기 목록은 각각 `GET /highlights?bookId=`, `GET /actions?bookId=`로 따로 부른다(LIB-04).

### PATCH /books/{bookId} · DELETE /books/{bookId}

- PATCH: `{ "title", "author", "status": "finished" }` 중 보낸 것만. `finished`로 바꾸면 서재의 읽는 책에서 빠진다.
- DELETE: `204`. 진행 중인 세션이 있는 책은 `409 BOOK_HAS_OPEN_SESSION`. 사진·문장·해보기는 함께 지우고, 저장소의 사진 파일은 뒤에서 지운다(LIB-05, P-DATA-02).

## 독서 세션과 사진 업로드

사진 파일은 API 서버를 거치지 않고 발급받은 URL로 객체 저장소에 직접 올립니다. 서버는 "사진 등록"과 "업로드 완료 통보" 두 번만 받고, 완료 통보와 같은 트랜잭션에서 분석 작업을 큐에 넣습니다.

```mermaid
sequenceDiagram
  participant App as iOS 앱
  participant API as Spring API
  participant S3 as 객체 저장소
  participant Q as 작업 큐(DB)
  participant W as Python 워커
  App->>API: POST /sessions/{id}/photos (Idempotency-Key)
  API-->>App: photoId, uploadUrl(10분)
  App->>S3: PUT uploadUrl (JPEG)
  App->>API: POST /photos/{photoId}/uploaded
  API->>Q: PROCESSING_JOBS 등록(같은 트랜잭션)
  API-->>App: 202 status=queued
  W->>Q: FOR UPDATE SKIP LOCKED로 가져감
  W->>S3: 원본 읽기
  W->>API: 결과 저장(내부)
  Note over App,API: 독서 끝 후, 되짚어 보기 화면에서
  App->>API: GET /sessions/{id}/review (분석 중인 사진이 있을 때만 2초 폴링)
```

독서 중에는 분석 결과를 기다리지 않습니다. 찍은 사진 수는 앱이 직접 세고, 폴링은 독서를 끝낸 뒤 되짚어 보기 화면에서만 합니다. 모든 사진이 끝나거나 화면을 떠나면 멈춥니다(자세한 규칙은 되짚어 보기 섹션).

### POST /sessions

`{ "bookId": "bk_..." }` → `201` + 세션. 이미 열린 세션이 있으면 `409 SESSION_ALREADY_OPEN` + `details: { "sessionId": "se_...", "bookId": "bk_..." }`. 앱은 "지금 읽는 책을 끝낼까요?"를 묻고, 끝내기를 고르면 `end`를 부른 뒤 다시 시작한다(P-SES-01).

### GET /sessions/{sessionId} · POST /sessions/{sessionId}/end

```json
{ "id": "se_7h2m...", "bookId": "bk_...", "status": "open", "startedAt": "...", "lastActivityAt": "...", "endedAt": null, "photoCount": 3, "readSeconds": null }
```

- `end`는 `{ "endedAt": "..." }`(앱의 시각, 없으면 서버 시각)를 받고, 사진이 있으면 `status: "reviewing"`, 없으면 `"done"`으로 바꾼다. 이미 끝난 세션에 다시 부르면 현재 상태를 그대로 돌려준다(멱등).
- 서버는 마지막 활동 후 3시간이 지나면 스케줄러로 같은 처리를 한다. 읽은 시간은 마지막 활동 시각까지로 셈다(SES-04, P-SES-02).

### POST /sessions/{sessionId}/photos

```json
// 요청 (Idempotency-Key: 1f0c...)
{ "shotOrder": 4, "pageNumber": 158, "contentType": "image/jpeg", "byteSize": 812345, "blurScore": 0.82, "replacesPhotoId": null }

// 201 응답
{ "photoId": "ph_3n8x...", "uploadUrl": "https://storage...", "uploadHeaders": { "Content-Type": "image/jpeg" }, "expiresAt": "..." }
```

- 앱은 썸네일이 사라진 뒤(저장 확정 뒤)에 등록한다. 썸네일이 떠 있는 동안의 다시 찍기는 기기 안에서 끝난다(CAP-02).
- `pageNumber`는 선택(CAP-06). 긴 변 2048px JPEG, 최대 8MB. 넘으면 `413 PHOTO_TOO_LARGE`.
- 되짚어 보기에서 다시 찍을 때는 `replacesPhotoId`를 보낸다. 새 사진은 같은 `shotOrder` 자리를 이어받고, 이전 사진과 그 결과는 새 사진 분석이 끝날 때 지운다(REV-08). 세션이 `reviewing`일 때도 허용한다.
- 세션당 50장을 넘으면 `409 PHOTO_LIMIT_REACHED`(P-CAP-04). 끝난 세션(`done`)이면 `409 SESSION_CLOSED`.
- 같은 `Idempotency-Key`로 다시 오면 같은 `photoId`와 새 `uploadUrl`을 준다. 오프라인에서 쌓여 있던 사진을 나중에 보내도 두 번 저장되지 않는다(CAP-05).
- **앱에서 하는 전처리**: HEIC를 JPEG(품질 0.7\~0.8)로 바꾸고 긴 변 2048px로 줄인다. 페이지 영역 찾기·기울기 보정(Vision 문서 영역 인식)과 흐림 검사도 앱에서 하고, 점수는 `blurScore`로 보낸다(CAP-03). 보정 전 원본은 올리지 않는다.
- **(실험) `clientOcr`**: 선택 항목. 앱이 Vision으로 인식한 글자와 위치를 같이 보낼 수 있다. `{ "engine": "apple-vision", "engineVersion": "iOS 26.0", "lines": [ { "text": "...", "bbox": [0.08, 0.21, 0.84, 0.03], "confidence": 0.94 } ] }`(bbox는 사진 대비 0\~1 비율). MVP 서버는 이 값을 저장만 하고 자체 OCR을 그대로 돌린다. 두 결과를 비교해 서버 OCR을 건너뛸지 정한다(열린 질문).

### POST /photos/{photoId}/uploaded

본문 없음 → `202 { "photoId": "ph_...", "status": "queued" }`. 서버는 저장소에 파일이 있는지 확인하고(`409 UPLOAD_NOT_FOUND`), 분석 작업을 등록한다. 이미 등록됐으면 현재 상태를 그대로 돌려준다. 세션의 `lastActivityAt`도 이때 갱신된다.

## 되짚어 보기

문장은 항상 "그 사진의 페이지 문장 목록에서 시작 번호\~끝 번호"로 주고받습니다(`start`, `end`, 0부터). 표시한 문장이든 추천이든 직접 고른 것이든 같은 모양이라, 묶음과 나누기도 번호 범위를 바꾸는 일일 뿐입니다. 진행 중인 선택은 사진마다 임시 저장하고, `complete`에서 한 번에 문장(`HIGHLIGHTS`)으로 확정합니다.

### GET /sessions/{sessionId}/review

```json
{
  "sessionId": "se_6a1p...", "status": "reviewing",
  "progress": { "total": 3, "ready": 2 }, "pollAfterMs": 2000,
  "photos": [
    {
      "photoId": "ph_1...", "shotOrder": 1, "pageNumber": 132, "status": "ready",
      "thumbnailUrl": "https://cdn.../thumb.jpg", "sentenceCount": 24,
      "marked": [
        { "start": 1, "end": 1, "text": "질문은 답보다 오래 남는다.", "markType": "highlighter" },
        { "start": 3, "end": 4, "text": "기록은 기억을 대신하지 않는다. 기록은 생각을 다시 시작하게 한다.", "markType": "highlighter" }
      ],
      "recommended": [ { "start": 5, "end": 5, "text": "기록이 생각의 지도가 된다." } ],
      "draft": null
    },
    { "photoId": "ph_3...", "shotOrder": 3, "pageNumber": 158, "status": "low_ocr", "thumbnailUrl": "...", "sentenceCount": 0, "marked": [], "recommended": [], "draft": null }
  ]
}
```

- 사진은 `shotOrder` 순. 분석 중인 사진은 `status: "processing"`이고 배열이 비어 있다. 하나라도 분석 중이면 `pollAfterMs`를 주고, 앱은 그 간격으로 다시 부른다. `ETag`를 주므로 바뀐 게 없으면 `304`(REV-01).
- `marked`는 미리 선택된 채로 보여 줄 묶음이고, 이어 칠한 문장은 서버가 이미 하나로 묶어 준다(REV-02, REV-03, P-REV-01). `recommended`는 최대 2개(P-REV-02). LLM이 실패했으면 빈 배열(P-JOB-03).
- `low_ocr`와 `failed`는 앱에서 같은 "글자를 잘 읽지 못했어요" 화면으로 보여 준다(REV-08). 구분은 통계용.
- `draft`는 이전에 저장해 둔 선택. 중간에 닫았다 돌아와도 그대로 이어진다(REV-13).

### GET /photos/{photoId}/sentences

"이 페이지의 다른 문장"을 펼칠 때만 부른다(REV-14). 페이지 전체라 첨 응답에 넣지 않는다.

```json
{ "sentences": [ { "idx": 0, "text": "우리는 답을 찾느라 질문을 잊는다." }, { "idx": 1, "text": "질문은 답보다 오래 남는다.", "marked": true }, { "idx": 5, "text": "기록이 생각의 지도가 된다.", "recommended": true } ] }
```

### GET /photos/{photoId}/image

`{ "url": "https://cdn.../original.jpg", "expiresAt": "..." }`. 원본은 서명된 URL로만 보여 주고 5분 뒤 만료된다(REV-07, REV-10).

앱은 기기에 남아 있는 사진(앱 전용 폴더, P-CAP-06)을 먼저 쓰고, 없을 때만 이 엔드포인트를 부른다. 내려받은 사진도 같은 폴더에 캐시한다. 실제 호출은 다른 기기·재설치 뒤나 오래된 문장의 원본을 볼 때가 대부분이다. 사진 앱에는 저장하지 않는다(P-CAP-05).

### PUT /sessions/{sessionId}/review/photos/{photoId}

사진 한 장을 떠날 때(다음 사진, 닫기)마다 그 사진의 선택을 통째로 보낸다. 같은 내용을 여러 번 보내도 결과가 같다(PUT).

```json
{
  "selections": [
    { "start": 1, "end": 1, "origin": "marked" },
    { "start": 3, "end": 3, "origin": "marked" },
    { "start": 4, "end": 4, "origin": "marked" },
    { "start": 7, "end": 7, "origin": "picked" }
  ],
  "manualTexts": [],
  "skipped": false
}
```

- 위 예는 3\~4번 묶음을 두 문장으로 나누고(REV-04), 다른 문장 7번을 더한 경우(REV-14). 목록에 없는 문장은 선택을 푸는 것이다.
- `origin`: `marked`(자동 판별), `recommended`, `picked`(다른 문장에서 고름). 저장 때 `detected_by`와 `review_status` 계산에 쓴다(해제율·채택률).
- 범위가 문장 목록 밖이거나 서로 겹치면 `422 INVALID_SELECTION`. 바로 옆 범위를 따로 보내는 것은 사용자가 나눈 것이므로 서버가 합치지 않는다.
- `manualTexts`는 직접 입력한 문장(각 1\~500자, P-REV-04). `low_ocr` 사진에서는 `selections`가 비고 이것만 쓴다(REV-10). 건너뛰기는 `skipped: true`.
- 응답은 `200` + 저장된 `draft`.

### POST /sessions/{sessionId}/review/complete

`Idempotency-Key` 필수. 본문 없음.

```json
// 200
{ "savedCount": 3, "sentenceCount": 4, "highlightIds": ["hl_...", "hl_...", "hl_..."], "next": "action" }
```

- 선택을 한 번도 저장하지 않은 사진은 `marked` 그대로(미리 선택된 상태)를 골랑다고 본다. A안의 기본값이다.
- 분석 중인 사진이 남아 있으면 `409 REVIEW_NOT_READY`(앱은 마지막 사진에서 기다리게 한다).
- `savedCount`는 남긴 개수(묶음은 1개, P-REV-06), `sentenceCount`는 실제 문장 수. 화면은 `savedCount`를 쓴다.
- 세션은 `done`이 되고, `savedCount`가 0이면 `next: "summary"`로 해보기 화면을 건너뛴다(ACT-01). 문장 임베딩과 태깅은 이 뒤 비동기로 만든다.

## 해보기(액션)

화면에서는 "해보기", API와 코드에서는 `action`입니다. 제안(`action-suggestion`)은 저장하기 전의 초안이고, 저장하면 해보기(`action`)가 됩니다. 한 세션에서 제안은 최대 3개가 한 묶음으로 나오고, 사용자는 그중 0\~3개를 골라 한 번에 저장합니다.

### POST /sessions/{sessionId}/action-suggestions

되짚어 보기를 마친 뒤 부른다. 이 세션에 제안이 이미 있으면 새로 만들지 않고 그것을 돌려준다(앱을 다시 열어도 LLM을 다시 부르지 않음).

```json
// 200
{
  "status": "proposed",
  "suggestions": [
    { "suggestionId": "as_5q...", "content": "이번 주 회의가 끝나면 배운 점을 한 줄 적어 보기", "sources": [ { "highlightId": "hl_...", "text": "기록은 기억을 대신하지 않는다. 기록은 생각을 다시 시작하게 한다.", "bookTitle": "[책 제목]", "page": 171 } ] },
    { "suggestionId": "as_5r...", "content": "자기 전에 오늘 떠오른 질문 하나를 메모에 남기기", "sources": [ { "highlightId": "hl_...", "text": "질문은 답보다 오래 남는다.", "bookTitle": "[책 제목]", "page": 132 } ] }
  ],
  "regenerationsLeft": 3
}
```

- 제안은 1\~3개. 남긴 문장이 적거나 서로 비슷해 억지스러운 제안만 나오면 3개를 채우지 않는다. 각 제안의 근거 문장은 이 세션에서 남긴 문장 중 1\~3개(P-ACT-01). 남긴 문장이 없는 세션이면 `409 NO_HIGHLIGHTS`.
- LLM 호출은 한 번에 묶음 전체를 만든다. 제한 시간(10초) 안에 못 받으면 `503 ACTION_UNAVAILABLE`. 앱은 "지금은 제안을 만들지 못했어요"와 함께 완료 요약으로 넘어간다(ACT-04). 연기되면 워커 비동기로 바꾼다(열린 질문).
- 마친 뒤(`finish` 이후) 다시 부르면 새로 만들지 않고 `status: "finished"`와 각 제안의 결과(`todo` 또는 `dismissed`)를 돌려준다.
- 세션당 `proposed` 상태는 최대 3개. 앱이 동시에 두 번 불러도 한 묶음만 생기도록 세션 행을 `FOR UPDATE`로 잠그고 만든다.

### POST /sessions/{sessionId}/action-suggestions/regenerate

`{ "keepIds": ["as_5q..."] }` → 새 묶음. 체크해 둔 제안(`keepIds`)은 그대로 두고 나머지만 새로 만들어, 합쳐서 최대 3개가 되게 한다. 바뀐 제안은 `replaced`. 세션당 3회를 넘으면 `409 REGENERATE_LIMIT`(P-ACT-02). 남은 횟수는 세션 단위로 셈다.

### POST /sessions/{sessionId}/action-suggestions/finish

`Idempotency-Key` 필수. 저장과 넘기기를 하나로 처리한다.

```json
// 요청: 고른 제안만, 문구를 고쳤으면 content도
{ "accept": [ { "suggestionId": "as_5q...", "content": "회의 끝에 배운 점 한 줄 적기" }, { "suggestionId": "as_5r..." } ] }

// 201
{ "actions": [ { "id": "ac_...", "content": "회의 끝에 배운 점 한 줄 적기", "status": "todo" }, { "id": "ac_...", "content": "...", "status": "todo" } ] }
```

- 고른 제안은 해보기(`todo`)가 되고, 고르지 않은 제안은 `dismissed`. `accept`가 빈 배열이면 넘기기다(ACT-02).
- 고친 문구는 1\~200자. LLM이 만든 원래 문구는 `originalContent`로 따로 남긴다(ACT-03, MY-08).
- 정말로 넘긴 것과 에러로 못 받은 것을 구분해 저장률을 계산한다. 이미 마친 세션이면 첫 응답을 그대로 돌려준다(멱등).

### GET /sessions/{sessionId}/summary

```json
{ "readSeconds": 3480, "photoCount": 4, "savedCount": 3, "actions": [ { "id": "ac_...", "content": "..." } ], "askNotification": true }
```

`askNotification`은 처음 끝낸 세션에서만 `true`(ACT-05, ACT-06).

### GET /actions · GET /actions/{actionId}

- 목록: `?status=todo|done&bookId=...&cursor=...`. `todo`는 저장한 날짜 역순, `done`은 완료한 날짜 역순. 응답에 `counts: { "todo": 3, "done": 4 }`를 함께 주어 "해본 것 4"를 바로 그린다(MY-06).
- 상세: 문구, 저장·완료 날짜, 출처 문장(`highlightId`, 책, 쪽수)(MY-07).

```json
{ "id": "ac_...", "content": "회의가 끝나면 배운 점을 한 줄 적어 보기", "status": "todo", "createdAt": "...", "doneAt": null, "sources": [ { "highlightId": "hl_...", "text": "...", "bookTitle": "[책 제목]", "page": 171 } ] }
```

### PATCH /actions/{actionId}

`{ "content": "..." }`(1\~200자, 빈 문구는 `422`) 또는 `{ "status": "done" }` / `{ "status": "todo" }`. `done`이면 서버가 `doneAt`을 기록하고, `todo`로 되돌리면 지운다. 취소선과 "잠시 뒤 내려가기"는 앱의 표현이고 서버는 상태만 바꾼다(MY-06, MY-08).

### DELETE /actions/{actionId} · POST /actions/{actionId}/restore

- DELETE: `204`. 바로 지우지 않고 `deleted_at`만 찍는다(소프트 삭제). 목록에서는 즉시 빠진다.
- restore: 삭제 10분 안에만 `200`, 지나면 `410 RESTORE_EXPIRED`. 앱의 "실행 취소"는 몇 초만 뜨지만, 네트워크가 끊겨도 복구되도록 서버는 여유를 둔다. 10분이 지나면 배치가 완전히 지운다. 출처 문장은 지우지 않는다(MY-09).

## 내 문장과 복습

### GET /highlights

`?bookId=&tag=&q=&cursor=&limit=`. 최근에 남긴 순서. `q`는 문장 본문(고친 글자 우선)·책 제목·저자에서 찾는다(MY-01, MY-02). 첫 버전은 PostgreSQL `pg_trgm` 인덱스로 부분 일치 검색을 하고, 형태소 검색은 필요할 때 본다.

```json
{
  "items": [
    { "id": "hl_...", "text": "질문은 답보다 오래 남는다.", "sentenceCount": 1, "book": { "id": "bk_...", "title": "[책 제목]" }, "page": 132, "markType": "highlighter", "tags": ["기록"], "savedAt": "..." }
  ],
  "nextCursor": "eyJ..."
}
```

목록은 본문을 다 내려주고 4줄 자르기는 앱이 한다. `text`는 고친 글자가 있으면 그것, 없으면 원문.

### GET /highlights/{highlightId}

목록 항목 + `originalText`(OCR 원문), `photoId`(원본은 `GET /photos/{photoId}/image`), `actions`(이 문장에서 나온 해보기). 직접 입력한 문장은 `markType: "manual"`이고 `originalText`가 없다(MY-03).

### GET /highlights/{highlightId}/similar

`{ "items": [ { "id": "hl_...", "text": "...", "bookTitle": "...", "score": 0.83 } ] }`. pgvector 코사인 유사도 상위 3개, 기준 미만은 빼고 빈 배열이면 앱이 영역을 숨긴다. 임베딩이 아직 없는 문장(방금 남긴 것)도 빈 배열(MY-04, P-MY-01).

### PATCH /highlights/{highlightId} · DELETE

- PATCH: `{ "correctedText": "...", "tags": ["기록", "습관"] }`. 글자를 고치면 임베딩을 다시 만든다. 태그는 사용자가 붙이는 것만(태그 제안은 다음 버전), 문장당 최대 5개, 각 1\~20자(MY-05).
- DELETE: `204`. 복습 대상에서 빠지고, 이 문장에서 나온 해보기는 남되 출처가 "지운 문장"으로 표시된다.

### 복습: 오늘의 문장과 응답

오늘의 복습 문장은 매일 새벽 배치가 사용자마다 하나씩 골라 `REVIEWS` 행(날짜, 문장, 응답)으로 만들어 둡니다. 서재의 `todayReview`와 푸시는 같은 행을 쓰고, 푸시는 사용자가 정한 시각에 스케줄러가 보냅니다(RVW-01, RVW-04, P-RVW-03).

- 푸시 본문: `{ "aps": { "alert": { "title": "어제 먹은 문장, 다시 꺼내 볼까요?", "body": "질문은 답보다 오래 남는다" } }, "reviewId": "rv_..." }`. 미리보기 숨김이면 `title`만 "오늘의 문장이 도착했어요"로 보내고 `body`는 비운다(RVW-02).
- 앱은 푸시의 `reviewId`로 복습 카드를 연다. 카드 내용은 `GET /highlights/{highlightId}`를 쓴다.

### POST /reviews/{reviewId}/answer

`{ "answer": "remembered" | "skip" }` → `204`. 다시 보내면 덮어쓴다. 응답은 다음 복습 간격 계산에 쓰고(RVW-03), 카드를 열기만 한 것은 `review_opened` 이벤트로 따로 셈다.

## 이벤트

### POST /events

저장되지 않는 행동(다른 문장 펼침, 흐림 경고, 복습 카드 열기 등)만 앱이 모아서 보냅니다. 저장 결과로 알 수 있는 것은 서버가 직접 기록하므로 보내지 않습니다. 이벤트 이름과 속성은 성공 지표 문서의 "이벤트 정의"를 따릅니다.

```json
{
  "events": [
    { "eventId": "8b1e...", "name": "more_sentences_opened", "occurredAt": "2026-10-24T01:20:11Z", "sessionId": "se_...", "props": { "photoId": "ph_...", "addedCount": 1 } },
    { "eventId": "8b1f...", "name": "low_ocr_resolved", "occurredAt": "2026-10-24T01:21:40Z", "sessionId": "se_...", "props": { "choice": "manual" } }
  ]
}
```

- 한 번에 최대 100개. 앱은 30초마다, 또는 앱이 백그라운드로 갈 때 보낸다.
- `eventId`(앱이 만든 UUID)로 중복을 걸러, 재전송해도 한 번만 쌓인다.
- 응답은 `202 { "accepted": 2, "rejected": [] }`. 이름이 목록에 없거나 속성이 틀린 것은 `rejected`에 이유와 함께 돌려주고 나머지는 받는다.
- 문장 본문은 넣지 않는다. ID와 숫자만.

## 상태 값

상태는 서버가 바꾸고, 앱은 응답의 `status`를 보고 화면을 고릅니다. 아래 화살표 밖의 전이는 `409 INVALID_STATE`입니다.

```mermaid
stateDiagram-v2
  direction LR
  state "독서 세션" as S {
    [*] --> open: POST /sessions
    open --> reviewing: end (사진 있음) · 3시간 무활동
    open --> done: end (사진 없음)
    reviewing --> done: review/complete
  }
```

```mermaid
stateDiagram-v2
  direction LR
  state "사진" as P {
    [*] --> registered: POST photos
    registered --> queued: uploaded
    queued --> processing: 워커가 가져감
    processing --> ready
    processing --> low_ocr: 신뢰도 미달(P-REV-03)
    processing --> queued: 실패 · 재시도 3회까지
    processing --> failed: 재시도 소진
    ready --> replaced: 다시 찍기
    low_ocr --> replaced: 다시 찍기
    failed --> replaced: 다시 찍기
  }
```

| 대상 | 값 | 뜻 |
| --- | --- | --- |
| 문장 `reviewStatus` | `confirmed` | 남긴 문장. 내 문장·복습에 나오는 것은 이것뿐 |
|  | `dismissed` | 미리 선택됐지만 푼 것, 또는 보여 준 추천 중 고르지 않은 것. 화면에는 안 나오고 해제율·채택률 계산에만 쓴다 |
| 문장 `detectedBy` | `opencv` · `llm` · `user` | 표시 감지 · 추천 · 다른 문장에서 고름이나 직접 입력 |
| 문장 `markType` | `highlighter` · `underline` · `none` · `manual` | 형광펜 · 밑줄 · 표시 없음(추천·고름) · 직접 입력 |
| 해보기 `status` | `proposed` → `todo` · `dismissed` · `replaced` | 제안 단계(세션당 최대 3개). finish에서 고른 것은 `todo`, 고르지 않은 것은 `dismissed`, regenerate로 바뀐 것은 `replaced` |
|  | `todo` ↔ `done` | 해볼 것 / 해본 것 |
|  | `deleted_at` | 상태와 별도인 소프트 삭제 시각. 10분 안에 restore 가능 |
| 복습 `answer` | `null` · `remembered` · `skip` | 복습 카드 응답 |

제안과 저장한 해보기는 같은 `ACTION_ITEMS` 테이블에 상태만 달리해 둡니다. 그래서 "제안된 것 중 저장한 비율"을 테이블 하나로 계산할 수 있습니다.

## 에러 코드

앱은 `code`로 분기하고, `message`는 그대로 띄워도 되는 문장으로 줍니다. 표에 없는 서버 오류는 `500 INTERNAL`이고, 응답 헤더의 `X-Request-Id`로 로그를 찾습니다.

| HTTP | code | 언제 | 앱이 할 일 |
| --- | --- | --- | --- |
| 400 | `BAD_REQUEST` | 형식이 틀린 요청 | 개발 중 버그. 사용자에게는 일반 오류 문구 |
| 401 | `UNAUTHORIZED` | 액세스 토큰 없음·만료 | `/auth/refresh` 후 한 번 재시도 |
| 401 | `REFRESH_TOKEN_INVALID` | 리프레시 만료·폐기 | 로그인 화면 |
| 401 | `PROVIDER_TOKEN_INVALID` | 소셜 토큰 검증 실패 | 다시 로그인 |
| 403 | `FORBIDDEN` | 다른 사용자의 리소스 | 있어서는 안 됨. 로그 |
| 404 | `NOT_FOUND` | 없거나 지운 리소스 | 목록으로 돌아감 |
| 409 | `ACCOUNT_EXISTS` | 같은 이메일, 다른 공급자 | 계정 연결 안내(AUTH-03) |
| 409 | `BOOK_DUPLICATE` | 같은 책이 이미 있음 | 그 책으로 이동(LIB-03) |
| 409 | `BOOK_HAS_OPEN_SESSION` | 읽는 중인 책 삭제 | 세션을 끝내라고 안내 |
| 409 | `SESSION_ALREADY_OPEN` | 세션이 이미 열려 있음 | "지금 읽는 책을 끝낼까요?"(P-SES-01) |
| 409 | `SESSION_CLOSED` | 끝난 세션에 사진 추가 | 새 세션 시작 안내 |
| 409 | `PHOTO_LIMIT_REACHED` | 세션당 50장 초과 | 세션 끝내기 안내(P-CAP-04) |
| 409 | `UPLOAD_NOT_FOUND` | 파일이 저장소에 없음 | 업로드부터 다시 |
| 409 | `REVIEW_NOT_READY` | 분석 중인 사진이 남음 | 진행 표시를 보여 주고 기다림 |
| 409 | `NO_HIGHLIGHTS` | 남긴 문장 없이 해보기 요청 | 완료 요약으로 |
| 409 | `REGENERATE_LIMIT` | 다시 제안 3회 초과 | 버튼 비활성(P-ACT-02) |
| 409 | `INVALID_STATE` | 허용되지 않는 상태 전이 | 리소스를 다시 불러옴 |
| 410 | `RESTORE_EXPIRED` | 삭제 10분 후 복구 | 실행 취소 숨김 |
| 413 | `PHOTO_TOO_LARGE` | 8MB 초과 | 다시 압축해 올림 |
| 422 | `INVALID_SELECTION` | 문장 범위가 틀림·겹침 | 되짚어 보기를 다시 불러옴 |
| 422 | `VALIDATION_FAILED` | 길이·필수값 위반 | `details.fields`로 칸 아래 안내 |
| 429 | `RATE_LIMITED` | 요청 제한 | `Retry-After` 후 재시도 |
| 503 | `ACTION_UNAVAILABLE` | LLM 실패·시간 초과 | 완료 요약으로 넘김(ACT-04) |

## 열린 질문

- **(결정) ERD에 더할 테이블**: `REVIEWS`(일별 복습 문장·응답), `DEVICES`(푸시 토큰), `REFRESH_TOKENS`, `AUTH_PROVIDERS`(계정당 여러 공급자), `REVIEW_DRAFTS`(사진별 임시 선택), `EVENTS`, `IDEMPOTENCY_KEYS`를 추가하고, `ACTION_ITEMS`에 `status`, `original_content`, `deleted_at`을 더했다. 개발 계획 문서의 ERD에 반영했다(2026-10-24).
- **되짚어 보기 갱신 방식**: 첫 버전은 폴링(2초 + ETag). 대기 시간이 길면 SSE나 사일런트 푸시로 바꿀지 본다.
- **해보기 제안을 동기로 둘지**: 지금은 요청 안에서 LLM을 부른다(10초 제한). `complete` 직후 워커가 미리 만들어 두고 앱은 조회만 하는 방식이 더 빠르다. p95 지연을 보고 정한다.
- **원본 사진 주소**: 서명된 URL(5분)을 매번 발급할지, CDN 서명 쿠키로 할지.
- **(결정) 오프라인 되짚어 보기**: MVP에서 뺀다. 사진은 오프라인에서도 쌓였다가 올라가므로(CAP-05) 기록은 잃지 않고, 되짚어 보기만 연결이 필요하다. 연결이 없으면 "연결되면 되짚어 볼 수 있어요"를 보여 주고 서재에서 이어서 한다.
- **(결정) API 버전과 앱 최소 버전**: `GET /app-config`를 둔다(인증과 계정 섹션). 최소 지원 앱 버전과 정책 값을 서버가 내려주고, 앱은 숫자를 하드코딩하지 않는다.
- **기기 OCR과 서버 OCR (실험, 개발 중 변동 가능)**: 처음에는 앱이 `clientOcr`를 함께 보내고 서버는 자체 OCR도 돌려 둘을 기록한다. 같은 사진에서 글자 정확도(사용자 수정률로 추정), 문장 나누기 품질, 처리 시간, 비용을 비교해 세 가지 중 하나를 고른다. ① 서버 OCR 유지 ② 기기 OCR을 기본으로, 신뢰도가 낮을 때만 서버 OCR ③ 기기 OCR만. 형광펜·밑줄 판별은 어느 쪽이든 서버에서 이미지로 한다. 결과는 ADR로 남긴다. 실험 결과에 따라 `clientOcr`의 모양이나 여부가 바뀔 수 있다.
