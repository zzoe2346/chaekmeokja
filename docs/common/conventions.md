# API 공통 규칙

책먹자 iOS 앱이 Spring 서버와 주고받는 REST API의 MVP 범위입니다. 각 엔드포인트에는 기능 명세의 ID(SES-01, REV-14 등)와 정책 ID(P-)를 달아, 어느 요구사항을 위한 것인지 추적할 수 있게 했습니다. 개발을 시작하면 이 문서를 OpenAPI 3.1 파일로 옮기고, 그때부터는 코드의 OpenAPI가 기준이 됩니다.

## 공통 규칙

| 항목 | 규칙 |
| --- | --- |
| 기본 주소 | `https://chaekmeokja-api.jeongseonghun.com/v1` (경로에 버전, 호환되지 않는 변경만 `v2`) |
| 인증 | `Authorization: Bearer <access token>`. 액세스 토큰 JWT 1시간, 리프레시 토큰 30일(쓸 때마다 교체, P-AUTH-01). 인증이 필요 없는 건 로그인·갱신뿐 |
| 형식 | 요청·응답 모두 JSON, 필드는 camelCase. 사진 파일만 객체 저장소로 직접 올린다 |
| 성공 응답 | 본문에 리소스를 그대로 담는다(감싸는 `data` 없음). 목록은 `{ "items": [...], "nextCursor": "..." }` |
| 에러 응답 | HTTP 상태 코드 + `{ "code": "SESSION_ALREADY_OPEN", "message": "이미 읽고 있는 책이 있어요", "details": {...} }`. `message`는 화면에 바로 띄울 수 있는 문장, 분기는 `code`로 한다 |
| 페이지네이션 | 커서 방식. `?cursor=...&limit=20`(최대 50). 마지막 페이지면 `nextCursor: null`. `limit`이 숫자가 아니거나 1~50 밖이면 `422 VALIDATION_FAILED`(맞추어 주지 않는다), 받은 적 없는 `cursor`는 `400 BAD_REQUEST`. 커서는 불투명 문자열이라 앱은 받은 값을 그대로 돌려준다 |
| 멱등성 | 사진 등록, 되짚어 보기 완료, 해보기 저장은 `Idempotency-Key` 헤더(클라이언트 UUID)를 받는다. 같은 사용자·엔드포인트·키로 24시간 안에 다시 오면 첫 응답을 그대로 돌려준다. 처리 중에 또 오면 `409 IDEMPOTENCY_IN_PROGRESS`, 같은 키에 다른 본문이면 `422 IDEMPOTENCY_KEY_REUSED`. 사진 등록만 예외로 같은 사진에 새 업로드 주소를 준다. 이벤트는 `eventId`로 거른다(P-CAP-03, [ADR 0010](../dev/decisions/0010-idempotency.md)) |
| ID | 외부에 노출하는 ID는 문자열(`bk_8f3k...`처럼 종류 접두어 + 임의값). DB의 bigint는 드러내지 않는다 |
| 시간 | ISO 8601, UTC(`2026-10-24T01:14:00Z`). 알림 시각처럼 사용자 현지 시각이 필요한 것만 `"21:00"` + `timeZone: "Asia/Seoul"` |
| 부분 수정 | `PATCH`는 보낸 필드만 바꾼다 |
| 요청 제한 | 사용자당 분당 120회. LLM을 부르는 요청(해보기 제안·다시 제안·AI 교정)은 따로 제한(해보기 P-ACT-02, AI 교정 [P-MY-03](../work/2026-11-05-highlight-my-sentences/spec.md)). 넘으면 `429` + `Retry-After` |


## 엔드포인트 한눈에 보기

엔드포인트는 44개이고, 표에서는 짝이 되는 두 개를 한 줄로 묶은 곳이 있습니다. 자세한 요청·응답은 아래 각 섹션에 있습니다.

| 영역 | 메서드 | 경로 | 하는 일 | 관련 ID |
| --- | --- | --- | --- | --- |
| 인증 | POST | `/auth/{provider}/login` | 소셜 로그인(apple·kakao·google·naver), 첫 로그인이면 가입 | AUTH-01 |
| 인증 | POST | `/auth/link` | 같은 이메일의 다른 공급자를 기존 계정에 연결 | AUTH-03 |
| 인증 | POST | `/auth/refresh` | 토큰 갱신 | AUTH-02 |
| 인증 | POST | `/auth/logout` | 로그아웃, 리프레시 토큰 폐기 | SET-04 |
| 계정 | GET | `/me` | 내 정보와 연결된 공급자, 설정, 동의 기록 | SET-03 |
| 계정 | POST | `/me/agreements` | 나이 확인·약관·AI 처리 안내 버전 기록 | AUTH-04, AUTH-05 |
| 계정 | PATCH | `/me/settings` | 복습 알림 켜기·시간, 미리보기 숨김, 시간대, 알림 물어봤음 | SET-01, SET-02, ACT-06 |
| 계정 | DELETE | `/me` | 계정 삭제(사유 선택) | SET-05 |
| 계정 | PUT | `/me/devices/{deviceId}` | 푸시 토큰 등록·갱신 | RVW-01 |
| 계정 | DELETE | `/me/devices/{deviceId}` | 푸시 토큰 해제 | SET-04 |
| 서재 | GET | `/library` | 서재 홈 한 번에: 진행 중 세션, 이어서 하기 목록, 읽는 책, 다 읽은 책 수, 오늘의 복습, 최근 문장 | LIB-01, RVW-04, REV-13, ACT-07 |
| 책 | GET | `/books` | 책 목록(`?status=reading\|finished`) | LIB-01 |
| 책 | POST | `/books` | 책 추가 | LIB-03 |
| 책 | GET | `/books/{bookId}` | 책 상세: 세션 목록, 문장 수, 해보기 수 | LIB-04 |
| 책 | PATCH | `/books/{bookId}` | 제목·저자 수정, 다 읽음·다시 읽는 중 | LIB-05, LIB-06 |
| 책 | DELETE | `/books/{bookId}` | 책과 그 사진·문장·해보기 삭제 | LIB-05 |
| 세션 | POST | `/sessions` | 독서 시작 | SES-01 |
| 세션 | GET | `/sessions/{sessionId}` | 세션 상태, 사진 수, 읽은 시간 | SES-02 |
| 세션 | POST | `/sessions/{sessionId}/end` | 독서 끝 | SES-03 |
| 사진 | POST | `/sessions/{sessionId}/photos` | 사진 등록 + 업로드 URL 발급(다시 찍기면 교체). 기준 [`photo-capture`](../work/2026-11-05-photo-capture/spec.md) | CAP-01, CAP-04, CAP-06, REV-08 |
| 사진 | POST | `/photos/{photoId}/uploaded` | 업로드 완료 통보 → 분석 작업 등록. 기준 [`photo-capture`](../work/2026-11-05-photo-capture/spec.md) | CAP-04, CAP-05 |
| 사진 | PATCH | `/photos/{photoId}` | 쪽수 고치기. 기준 [`photo-capture`](../work/2026-11-05-photo-capture/spec.md) | CAP-06 |
| 되짚어 보기 | GET | `/sessions/{sessionId}/review` | 사진별 표시한 문장·추천 문장·처리 상태. 기준 [`review-look-back`](../work/2026-11-05-review-look-back/spec.md) | REV-01\~03, REV-06, REV-08 |
| 되짚어 보기 | GET | `/photos/{photoId}/sentences` | 이 페이지의 다른 문장(페이지 전체 문장). 기준 [`review-look-back`](../work/2026-11-05-review-look-back/spec.md) | REV-14 |
| 되짚어 보기 | GET | `/photos/{photoId}/image` | 원본 사진 보기용 URL. 기준 [`review-look-back`](../work/2026-11-05-review-look-back/spec.md) | REV-07, REV-10 |
| 되짚어 보기 | PUT | `/sessions/{sessionId}/review/photos/{photoId}` | 사진 한 장의 선택·직접 입력·건너뛰기·쪽수 임시 저장. 기준 [`review-look-back`](../work/2026-11-05-review-look-back/spec.md) | REV-02\~05, REV-10, REV-13, CAP-06 |
| 되짚어 보기 | POST | `/sessions/{sessionId}/review/complete` | 되짚어 보기 마침 → 문장 확정. 기준 [`review-look-back`](../work/2026-11-05-review-look-back/spec.md) | REV-12 |
| 해보기 | POST | `/sessions/{sessionId}/action-suggestions` | 오늘 해볼 것 최대 3개 받기(이미 있으면 그대로). 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | ACT-01, ACT-04, ACT-07 |
| 해보기 | POST | `/sessions/{sessionId}/action-suggestions/regenerate` | 다시 제안받기(고르지 않은 것만 교체). 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | ACT-02 |
| 해보기 | POST | `/sessions/{sessionId}/action-suggestions/finish` | 고른 것 저장(문구 고쳐서 가능), 0개면 넘기기. 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | ACT-02, ACT-03 |
| 해보기 | GET | `/sessions/{sessionId}/summary` | 완료 요약. 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | ACT-05, ACT-06 |
| 해보기 | GET | `/actions` | 해볼 것 / 해본 것 목록(`?status=todo\|done`). 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | MY-06 |
| 해보기 | GET | `/actions/{actionId}` | 해보기 상세와 출처 문장. 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | MY-07 |
| 해보기 | PATCH | `/actions/{actionId}` | 문구 수정, 완료·되돌리기. 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | MY-06, MY-08 |
| 해보기 | DELETE / POST | `/actions/{actionId}`, `/actions/{actionId}/restore` | 삭제와 실행 취소. 기준 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) | MY-09 |
| 문장 | GET | `/highlights` | 내 문장 목록·검색(`?bookId&q`). 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | MY-01, MY-02 |
| 문장 | GET | `/highlights/{highlightId}` | 문장 상세. 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | MY-03 |
| 문장 | GET | `/highlights/{highlightId}/similar` | 연관 있는 문장. 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | MY-04 |
| 문장 | PATCH / DELETE | `/highlights/{highlightId}` | 글자 고치기(직접·AI 적용), 삭제. 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | MY-05 |
| 문장 | POST | `/highlights/{highlightId}/ai-correction` | AI 교정 결과 미리 받기(저장 안 함). 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | MY-05 |
| 이벤트 | POST | `/events` | 클라이언트 이벤트 묶음 전송 | [`events.md`](events.md) |
| 앱 | GET | `/app-config` | 최소 지원 앱 버전과 정책 값(인증 없음) | 정책 표 전체 |


## 상태 값

상태는 서버가 바꾸고, 앱은 응답의 `status`를 보고 화면을 고릅니다. 아래 화살표 밖의 전이는 `409 INVALID_STATE`입니다.

```mermaid
stateDiagram-v2
  direction LR
  state "독서 세션" as S {
    [*] --> open: POST /sessions
    open --> reviewing: end · 시작 후 6시간 (사진 있음)
    open --> done: end · 시작 후 6시간 (사진 없음)
    done --> reviewing: 사진 0장이던 세션에 늦은 사진 도착
    reviewing --> done: review/complete
  }
```

- 세션 `done`에는 두 가지가 있다: 사진 없이 끝난 것(늦은 사진을 받으면 `reviewing`으로 돌아감)과 `review/complete`를 마친 것(사진을 더 받지 않음, `SESSION_CLOSED`). 둘은 `review_completed_at`으로 구분한다.
- "이어서 하기"(`GET /library`의 `pending`)는 `reviewing` 세션과, `done`이고 해보기 제안이 `generated`(만들었지만 마치지 않음)인 세션이다([`action-suggest`](../work/2026-11-05-action-suggest/spec.md)). 별도 상태는 두지 않는다.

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
    registered --> replaced: 다시 찍기
    queued --> replaced: 다시 찍기
    processing --> replaced: 다시 찍기
    ready --> replaced: 다시 찍기
    low_ocr --> replaced: 다시 찍기
    failed --> replaced: 다시 찍기
  }
```

| 대상 | 값 | 뜻 |
| --- | --- | --- |
| 문장 `reviewStatus` | `confirmed` | 남긴 문장. 내 문장·복습에 나오는 것은 이것뿐 |
|  | `dismissed` | 미리 선택됐지만 푼 것, 또는 보여 준 추천 중 고르지 않은 것. 화면에는 안 나오고 해제율·채택률 계산에만 쓴다 |
| 문장 `detectedBy` | `opencv` · `llm` · `user` | 표시 감지 · LLM이 고름(핵심 문장 추천, 또는 애매한 밑줄의 LLM 보조 판별) · 다른 문장에서 고름이나 직접 입력. `llm`의 두 경우는 `markType`으로 가른다: 추천은 `none`, 표시 판별은 `underline` 등 표시 종류. 해제율·채택률은 이 조합으로 따로 센다 |
| 문장 `markType` | `highlighter` · `underline` · `none` · `manual` | 형광펜 · 밑줄 · 표시 없음(추천·고름) · 직접 입력 |
| 해보기 `status` | `proposed` → `todo` · `dismissed` · `replaced` | 제안 단계(세션당 최대 3개). finish에서 고른 것은 `todo`, 고르지 않은 것은 `dismissed`, regenerate로 바뀐 것은 `replaced`. 세션의 제안 상태(`none`·`generating`·`generated`·`finished`)는 [`action-suggest`](../work/2026-11-05-action-suggest/spec.md) "제안 상태" 표 |
|  | `todo` ↔ `done` | 해볼 것 / 해본 것 |
|  | `deleted_at` | 상태와 별도인 소프트 삭제 시각. 10분 안에 restore 가능 |

제안과 저장한 해보기는 같은 `ACTION_ITEMS` 테이블에 상태만 달리해 둡니다. 그래서 "제안된 것 중 저장한 비율"을 테이블 하나로 계산할 수 있습니다.


## 에러 코드

앱은 `code`로 분기하고, `message`는 그대로 띄워도 되는 문장으로 줍니다. 표에 없는 서버 오류는 `500 INTERNAL`이고, 응답 헤더의 `X-Request-Id`로 로그를 찾습니다.

| HTTP | code | 언제 | 앱이 할 일 |
| --- | --- | --- | --- |
| 400 | `BAD_REQUEST` | 형식이 틀린 요청 | 개발 중 버그. 사용자에게는 일반 오류 문구 |
| 401 | `UNAUTHORIZED` | 액세스 토큰 없음·만료 | `/auth/refresh` 후 한 번 재시도 |
| 401 | `REFRESH_TOKEN_INVALID` | 리프레시 만료·폐기 | 로그인 화면 |
| 401 | `PROVIDER_TOKEN_INVALID` | 소셜 토큰 검증 실패 | 다시 로그인 |
| 403 | `FORBIDDEN` | 권한이 없는 요청. 다른 사용자의 리소스에는 쓰지 않는다(`404 NOT_FOUND`) | 있어서는 안 됨. 로그 |
| 404 | `NOT_FOUND` | 없거나 지운 리소스, 다른 사용자의 리소스(있는지 알리지 않는다) | 목록으로 돌아감 |
| 409 | `ACCOUNT_EXISTS` | 같은 이메일, 다른 공급자 | 계정 연결 안내(AUTH-03) |
| 409 | `BOOK_DUPLICATE` | 같은 책이 이미 있음 | 그 책으로 이동(LIB-03) |
| 409 | `BOOK_HAS_OPEN_SESSION` | 읽는 중인 책 삭제 | 세션을 끝내라고 안내 |
| 409 | `SESSION_ALREADY_OPEN` | 세션이 이미 열려 있음 | 앱은 열린 세션의 독서 중 화면으로 이동(P-SES-01) |
| 409 | `SESSION_CLOSED` | 되짚어 보기를 마친 세션에 사진 추가 | 새 세션 시작 안내 |
| 409 | `PHOTO_LIMIT_REACHED` | 세션당 50장 초과 | 세션 끝내기 안내(P-CAP-04) |
| 409 | `UPLOAD_NOT_FOUND` | 파일이 저장소에 없음 | 업로드부터 다시 |
| 409 | `REVIEW_NOT_READY` | 분석 중인 사진이 남음 | 진행 표시를 보여 주고 기다림 |
| 409 | `NO_HIGHLIGHTS` | 남긴 문장 없이 해보기 요청 | 완료 요약으로 |
| 409 | `REGENERATE_LIMIT` | 다시 제안 1회 초과 | 버튼 비활성(P-ACT-02) |
| 409 | `INVALID_STATE` | 허용되지 않는 상태 전이 | 리소스를 다시 불러옴 |
| 409 | `IDEMPOTENCY_IN_PROGRESS` | 같은 `Idempotency-Key` 요청을 아직 처리 중 | 잠시 뒤 같은 키로 다시 보냄(ADR 0010) |
| 409 | `SUGGESTION_IN_PROGRESS` | 이 세션의 해보기 제안을 만드는 중 | 잠시 뒤 다시 불러 만들어진 제안을 받음(ADR 0014) |
| 410 | `RESTORE_EXPIRED` | 삭제 10분 후 복구 | 실행 취소 숨김 |
| 413 | `PHOTO_TOO_LARGE` | 8MB 초과 | 다시 압축해 올림 |
| 422 | `INVALID_SELECTION` | 문장 범위가 틀림·겹침 | 되짚어 보기를 다시 불러옴 |
| 422 | `VALIDATION_FAILED` | 길이·필수값 위반 | `details.fields`로 칸 아래 안내 |
| 422 | `IDEMPOTENCY_KEY_REUSED` | 같은 `Idempotency-Key`에 다른 요청 본문 | 개발 중 버그. 새 키로 보냄(ADR 0010) |
| 429 | `RATE_LIMITED` | 요청 제한 | `Retry-After` 후 재시도 |
| 503 | `ACTION_UNAVAILABLE` | LLM 실패·시간 초과 | 완료 요약으로 넘김(ACT-04) |
| 503 | `AI_CORRECTION_UNAVAILABLE` | AI 교정 LLM 실패·시간 초과 | "지금은 고치지 못했어요", 직접 고치기는 그대로 가능(MY-05) |


## 앱 설정

### GET /app-config

인증 없이 부른다. 앱을 열 때 가장 먼저 한 번 부르고, 응답은 기기에 캐시해 두었다가 실패하면 마지막 값을 쓴다. 정책 값을 바꿀 때 앱 심사 없이 서버에서만 바꾼다.

```json
{
  "minSupportedVersion": "1.0.0", "latestVersion": "1.0.3", "updateMessage": null,
  "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-01", "aiProcessingVersion": "2026-11-13" },
  "policies": {
    "maxPhotosPerSession": 50, "blurWarnBelow": 0.3, "maxActionSuggestions": 3, "maxRegenerations": 1,
    "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
    "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
    "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200,
    "bookTitleMaxLength": 100, "bookAuthorMaxLength": 100, "reviewManualTextsMax": 10,
    "highlightEditMaxLength": 2000,
    "photoClientOcrMaxBytes": 262144, "photoClientOcrMaxLines": 300, "photoClientOcrMaxWordsPerLine": 120,
    "photoClientOcrMaxLineChars": 500
  }
}
```

앱 버전이 `minSupportedVersion`보다 낮으면 업데이트 화면만 보여 준다. `agreements`는 지금 이용약관·개인정보 처리방침·AI 처리 안내 버전이고, `GET /me`의 `agreements`가 `null`이거나 버전이 하나라도 다르면 앱이 동의 화면을 띄운다(AUTH-04, AUTH-05). AI 처리 안내 버전은 동의 화면 AI 처리 줄의 안내(업체, 보내는 것, 목적)를 바꿀 때 올린다. 값은 정책 표(P-)와 같아야 하고, 서버도 같은 설정에서 읽어 검증에 쓴다.
