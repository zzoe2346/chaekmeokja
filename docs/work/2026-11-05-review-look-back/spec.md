# Spec: 되짚어 보기 조회·임시 저장·완료

intent: [intent.md](intent.md) · previous: 옛 기획 [`2026-10-30-review`](../2026-10-30-review/spec.md)의 REV-01~15·P-REV-01~07
depends: 2026-11-05-photo-capture (`page_images`, `processing_jobs`, `Sessions.addPhoto`, 다시 찍기, `SessionsDeleting`, `PhotoStorage`를 만든다)
roadmap: 5

이 폴더가 REV의 기준 문서다. 화면 규칙(S08 A안, 문장 단위, 나누기 버튼, 글자를 못 읽은 사진, 오프라인)은 옛 기획 그대로 앱 몫이다. 완료 트랜잭션은 [ADR 0013](../../dev/decisions/0013-review-complete-transaction.md), 멱등성은 [ADR 0010](../../dev/decisions/0010-idempotency.md).

## Design

### 흐름

```
워커(이번에는 테스트 지원 코드): page_sentences 행 + page_images.status(ready·low_ocr·failed)
앱 ── GET /sessions/{id}/review ──▶ 사진별 marked·recommended·draft  (queued·processing이 있으면 pollAfterMs)
앱 ── PUT /sessions/{id}/review/photos/{photoId} ──▶ review_drafts (사진 떠날 때마다 통째로)
앱 ── POST /sessions/{id}/review/complete (Idempotency-Key) ──▶ highlights(confirmed·dismissed) + 세션 done + ReviewCompleted
```

### 문장 범위

- 문장은 늘 "그 사진의 페이지 문장 목록에서 `start`~`end`"(`idx`, 0부터, 둘 다 포함)다. 표시한 문장, 추천, 다른 문장에서 고른 것 모두 같은 모양이다.
- **표시 묶음**: `mark_type`이 있는 문장을 `mark_group`으로 모으고, 그 안에서 `idx`가 이어지는 구간마다 묶음 하나다(P-REV-01). 끊긴 곳이 있으면 둘로 나눈다.
- **추천**: `llm_rank`가 있는 문장을 순위 순으로 보고, 표시 묶음에 든 문장을 뺀 뒤 위에서 `review-recommended-max`(2)개(P-REV-02). 추천은 늘 한 문장(`start = end`)이다.
- 문장 글은 `raw_text`를 `idx` 순으로 공백 하나로 잇는다.

### GET /sessions/{sessionId}/review (REV-01·02·03·06·08·13)

```json
{
  "sessionId": "se_...", "status": "reviewing",
  "progress": { "total": 3, "ready": 2 }, "pollAfterMs": 2000,
  "photos": [
    { "photoId": "ph_...", "shotOrder": 1, "pageNumber": 132, "status": "ready",
      "sentenceCount": 24, "otherSentenceCount": 20,
      "marked": [ { "start": 3, "end": 4, "text": "…", "markType": "highlighter" } ],
      "recommended": [ { "start": 5, "end": 5, "text": "…" } ],
      "draft": { "selections": [ { "start": 3, "end": 3 } ], "manualTexts": [], "skipped": false, "updatedAt": "..." } }
  ]
}
```

- 남의 세션·없는 세션은 `404 NOT_FOUND`. 세션 상태는 따지지 않는다(마친 세션도 읽기는 된다).
- 사진은 `replaced`를 빼고 `shotOrder` 순이다. `status`는 사진 상태 그대로다(`registered`·`queued`·`processing`·`ready`·`low_ocr`·`failed`).
- `ready`가 아닌 사진은 `sentenceCount: 0`, 배열이 빈다.
- `progress.total`은 사진 수, `ready`는 `ready`·`low_ocr`·`failed` 수다.
- `pollAfterMs`(`review-poll-ms`)는 `queued`·`processing` 사진이 있을 때만 준다. 없으면 `null`이다. `registered`는 앱이 올리는 중이라 알고 있다(REV-15).
- `otherSentenceCount` = `sentenceCount` − (`marked` 문장 수 + `recommended` 수)(REV-14).
- `draft`는 저장한 선택이고, 없으면 `null`이다.
- `ETag`(응답 본문 해시)를 준다. `If-None-Match`가 같으면 `304`, 본문 없음.

### GET /photos/{photoId}/sentences (REV-14)

`{ "sentences": [ { "idx": 0, "text": "…", "marked": false, "recommended": false } ] }`

- 페이지 문장 전체를 `idx` 순으로 준다. `marked`는 표시 묶음에 들었는지, `recommended`는 위 추천 2개인지다.
- 남의 사진·없는 사진은 `404`, `replaced`는 `409 INVALID_STATE`. 분석 전이면 `sentences: []`.

### GET /photos/{photoId}/image (REV-07·10)

`{ "url": "https://...", "expiresAt": "..." }`

- 원본 GET 서명 주소, 유효 시간 `photo-view-url-ttl`(5분). 서명만 하고 저장소는 부르지 않는다.
- 남의 사진은 `404`, `registered`(아직 안 올라감)·`replaced`(파일 지움)는 `409 INVALID_STATE`. 세션 상태는 따지지 않는다(S13에서도 쓴다).

### PUT /sessions/{sessionId}/review/photos/{photoId} (REV-02·04·05·10·13, CAP-06)

```json
{ "selections": [ { "start": 1, "end": 1 }, { "start": 3, "end": 3 }, { "start": 4, "end": 4 } ],
  "manualTexts": ["…"], "skipped": false, "pageNumber": 158 }
```

→ `200 { "draft": { ... } }`

- 한 트랜잭션:
  1. 세션 행 `FOR UPDATE`(R1). 남의 세션·없는 세션은 `404`.
     - 되짚어 보기를 마쳤으면 `409 SESSION_CLOSED`.
     - `reviewing`이 아니면 `409 INVALID_STATE`.
  2. 사진이 이 세션의 것이 아니면 `404`. `replaced`면 `409 INVALID_STATE`. `ready`·`low_ocr`·`failed`가 아니면 `409 REVIEW_NOT_READY`.
  3. 검사하고 그 사진의 임시 저장을 통째로 바꾼다(upsert).
  4. `pageNumber`가 본문에 있으면 photo의 `Photos.changePageNumber`로 바꾼다(`null`이면 지움, 1~9999). 없으면 그대로 둔다.
- 검사:
  - `selections`: 각 `0 ≤ start ≤ end < sentenceCount`이어야 하고 서로 겹치지 않아야 한다. 어긋나면 `422 INVALID_SELECTION`. 바로 옆 범위를 따로 보내면 사용자가 나눈 것이니 합치지 않는다.
  - `manualTexts`: 각 1~`manual-text-max-length`(500)자, 최대 `review-manual-texts-max`(10)개. 어긋나면 `422 VALIDATION_FAILED`.
  - `skipped: true`이면 `selections`·`manualTexts`가 비어야 한다. 아니면 422 `VALIDATION_FAILED`.
  - 옛 기획의 `origin`은 받지 않는다. 출처는 완료 때 서버가 페이지 문장으로 계산한다.
- 같은 내용을 여러 번 보내도 결과가 같다.

### POST /sessions/{sessionId}/review/complete (REV-12, ADR 0013)

`Idempotency-Key` 필수, 본문 없음 → `200`

```json
{ "savedCount": 3, "sentenceCount": 4, "highlightIds": ["hl_...", "hl_...", "hl_..."], "next": "action" }
```

- **장부**(ADR 0010, event의 `Idempotency`). 엔드포인트 이름은 `review-complete`, 지문은 `sessionId`의 해시다.
  1. 별도 트랜잭션에서 `(user, endpoint, key)` 줄을 `processing`으로 넣는다(`ON CONFLICT DO NOTHING`).
     - 이미 있고 `done`이면 저장한 응답을 준다.
     - `processing`이면 `409 IDEMPOTENCY_IN_PROGRESS`.
     - 지문이 다르면 `422 IDEMPOTENCY_KEY_REUSED`.
     - `expires_at`(`idempotency-ttl`, 24시간)이 지난 줄은 없는 것으로 보고 덮어쓴다.
  2. 처리 트랜잭션 끝에서 그 줄을 `done` + 응답으로 바꾼다. 확정과 같은 트랜잭션이다.
  3. 처리 중 에러가 나면(4xx 포함) 별도 트랜잭션에서 그 줄을 지운다. 실패 응답은 저장하지 않는다.
- **처리 트랜잭션**:
  1. session의 `Sessions.lockForReview`: 만료 닫기 → 세션 행 `FOR UPDATE`. 남의 세션은 `404`.
     - 이미 마쳤으면(`review_completed_at` 있음) 그 세션의 `confirmed` 문장으로 같은 모양의 응답을 다시 만들어 `200`을 준다(ADR 0010 7번).
     - `open`이거나 사진 없이 끝난 `done`이면 `409 INVALID_STATE`.
  2. `queued`·`processing` 사진이 있으면 `409 REVIEW_NOT_READY`. `registered`는 막지 않고 확정에서 뺀다(R3).
  3. `ready`·`low_ocr`·`failed` 사진마다 `highlights` 행을 만든다(아래 "확정 규칙").
  4. `Sessions.completeReview`: `done`, `review_completed_at = 지금`.
  5. `ReviewCompleted(userId, sessionId, highlightIds)`를 낸다. ID는 내부 ID이고 문장 글은 넣지 않는다.
- `savedCount`는 `confirmed` 수(묶음은 1, P-REV-06), `sentenceCount`는 그 `sentence_count` 합(직접 입력은 1)이다.
- `highlightIds`는 `shotOrder` → `start` 순이고, 직접 입력은 그 사진의 마지막에 입력 순으로 온다.
- `next`: `savedCount > 0`이면 `action`, 0이면 `summary`.

### 확정 규칙 (사진 한 장)

| 임시 저장 | `confirmed` | `dismissed` |
| --- | --- | --- |
| 없음 | 표시 묶음마다 하나(A안 기본값) | 추천마다 하나 |
| `skipped` | 없음 | 표시 묶음마다, 추천마다 하나 |
| 있음 | `selections`마다 하나, `manualTexts`마다 하나 | 어느 선택에도 닿지 않은 표시 문장의 이어진 구간마다(묶음 안에서), 고르지 않은 추천마다 하나 |

- `markType`·`detectedBy`:
  - 범위가 표시 묶음 하나 안에 있으면: 그 묶음의 `mark_type`과 `mark_detected_by`(`opencv`·`llm`)
  - 아니고 한 문장이 추천이면: `none`, `llm`
  - 그 밖(다른 문장에서 고름, 묶음을 넘는 범위)이면: `none`, `user`
  - 직접 입력이면: `manual`, `user`, 범위는 `null`
- `text`는 위 "문장 범위"의 글이고, 직접 입력은 입력 그대로다.

### 다시 찍기와 지우기 (REV-08, LIB-05, R2)

- photo는 다시 찍기 등록 트랜잭션에서 `PhotoReplaced(imageId)`를 낸다. review가 `@EventListener`로 같은 트랜잭션 안에서 그 사진의 `page_sentences`·`review_drafts`를 지운다.
- 마친 세션에는 다시 찍기도 `SESSION_CLOSED`라, 확정 문장이 있는 사진은 다시 찍히지 않는다.
- `page_sentences`·`review_drafts`·`highlights`의 `image_id` 외래키는 `ON DELETE CASCADE`다. 책을 지워 photo가 사진 행을 지우면 함께 지워진다.

### 세션 쪽 바뀌는 것

- `reading_sessions.review_completed_at`(null 가능)을 더한다.
- `Sessions.addPhoto`: 세션이 `done`이고 `review_completed_at`이 있으면 `409 SESSION_CLOSED`. 사진 수 검사보다 먼저 본다. 같은 키 재등록(세션 검사보다 먼저, CAP)은 그대로 `200`이다.
- 공개 인터페이스에 `lockForReview`, `completeReview`, `reviewing(userId, limit)`·`reviewingCount(userId)`를 더한다.
- 세션 응답 모양은 그대로다(`review_completed_at`은 내보내지 않는다).

### GET /library의 pending (REV-13)

- `reviewing` 세션을 `ended_at` 내림차순으로 최대 `library-pending-limit`(20)개 준다. `pendingTotal`은 `reviewing` 세션 수다.
- 한 줄: `{ "type": "review", "sessionId", "bookTitle", "photoCount", "remainingPhotoCount", "endedAt" }`.
  - `remainingPhotoCount` = `photoCount` − 임시 저장이 있는 살아 있는 사진 수(D06).
- library가 `Sessions.reviewing`과 review의 `Reviews.draftedPhotoCounts(sessionIds)`, 책 제목을 모은다. `type: "action"` 줄은 action이 더한다.

### 데이터

새 마이그레이션 `V9__review.sql` (CAP의 `V8` 다음).

- `reading_sessions`에 `review_completed_at timestamptz`.
- `page_sentences` (review 소유, 워커가 쓴다, ADR 0012)

| 칸 | 뜻 |
| --- | --- |
| `id` | |
| `image_id` | FK `page_images` `ON DELETE CASCADE` |
| `idx` | 0부터. `(image_id, idx)` 유일 |
| `raw_text` | OCR 문장 |
| `bbox` | jsonb, null 가능 |
| `llm_rank`(1~4), `llm_prompt_version` | null 가능 |
| `mark_type`(`highlighter`·`underline`), `mark_group`, `mark_detected_by`(`opencv`·`llm`) | 표시 없으면 셋 다 null |
| `created_at` | |

- `review_drafts` (review): `image_id` PK·FK `ON DELETE CASCADE`, `selections` jsonb, `manual_texts` jsonb, `skipped`, `updated_at`.
- `highlights` (highlight 소유)

| 칸 | 뜻 |
| --- | --- |
| `id`, `public_id` | `hl_`, 유일 |
| `user_id` | FK `users` |
| `session_id` | FK `reading_sessions` |
| `image_id` | FK `page_images` `ON DELETE CASCADE` |
| `sentence_start_idx`, `sentence_end_idx` | 직접 입력이면 null |
| `sentence_count` | |
| `text` | |
| `edited_text`, `edit_method` | null. MY-05가 쓴다 |
| `mark_type`, `detected_by`, `review_status` | |
| `deleted_at` | null |
| `created_at`, `updated_at` | |

  - 인덱스 `(session_id)`.
  - `embedding`은 MY-04가 더한다.
- `idempotency_keys` (event): PK `(user_id, endpoint, key)`, `request_hash`, `status`(`processing`·`done`), `response` jsonb, `expires_at`, `created_at`.

### 설정

| 키 | 기본 | 앱에 | 뜻 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.review-poll-ms` | 2000 (있음) | 예 | `pollAfterMs` |
| `chaekmeokja.policies.manual-text-max-length` | 500 (있음) | 예 | P-REV-04 |
| `chaekmeokja.policies.review-recommended-max` | 2 | 아니오 | P-REV-02 |
| `chaekmeokja.policies.review-manual-texts-max` | 10 | 예 | 사진 한 장의 직접 입력 수 |
| `chaekmeokja.policies.photo-view-url-ttl` | `5m` | 아니오 | 원본 보기 주소 |
| `chaekmeokja.policies.idempotency-ttl` | `24h` | 아니오 | 장부 보관(ADR 0010) |
| `chaekmeokja.policies.library-pending-limit` | 20 | 아니오 | `pending` 수 |

### 정책 (옛 기획에서 옮김)

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-REV-01 | 묶음 기준 | 같은 사진 안에서 이웃한 문장의 표시 영역이 이어질 때 | 형광펜이 문장 경계를 넘나드는 실험 결과를 반영 |
| P-REV-02 | 추천 문장 수 | 사진당 최대 2개 | 많으면 고르는 부담이 커진다 |
| P-REV-03 | 낮은 인식 기준 | OCR 신뢰도 평균 0.6 미만 또는 읽은 글자 30자 미만 | 워커가 `low_ocr`로 쓴다. 한국어 OCR 비교 후 다시 정한다 |
| P-REV-04 | 직접 입력 길이 | 1~500자, 사진당 10개까지 | 한 문단까지는 받되 페이지 통째 입력은 막는다 |
| P-REV-05 | 문장 길이 구간 | 짧음 40자 이하, 보통 90자 이하, 김 91자 이상 | 앱. SentenceCard 기준과 같다 |
| P-REV-06 | 문장 개수 세기 | 남긴 개수로 셈(묶음은 1개) | `savedCount` |
| P-REV-07 | 끝내지 않은 되짚어 보기 | 기한 없이 남긴다. 자동 확정·자동 삭제하지 않는다 | 사용자 모르게 문장이 저장되거나 사라지지 않게 |

### 모듈

- `review`(새 모듈):
  - 표: `page_sentences`, `review_drafts`
  - API: 조회, 다른 문장, 임시 저장, 완료
  - `PhotoReplaced` 리스너
  - 공개: `Reviews.draftedPhotoCounts`, 이벤트 `ReviewCompleted`
- `highlight`(새 모듈): `highlights` 표, 공개 `Highlights.confirm(...)`(행 만들기)·`Highlights.forSession(sessionId)`(완료 응답 다시 만들기). 목록·검색 API는 highlights 폴더.
- `event`(새 모듈): `idempotency_keys`, 공개 `Idempotency`. 이벤트 수집은 나중에.
- `photo`:
  - `GET /photos/{id}/image`, 이벤트 `PhotoReplaced`
  - 공개 `Photos.forSession(sessionId)`·`Photos.find(userId, photoPublicId)`·`changePageNumber`
- `session`: `review_completed_at`, `SESSION_CLOSED`, 위 공개 메서드.
- `library`: `pending`·`pendingTotal`.
- 의존: review → photo·session·highlight·event, photo → session, library → review·session·book. 거꾸로는 없다(ADR 0008 검사).

### 같이 고칠 문서

- `common/data-model.md`:
  - `PAGE_SENTENCES`에 `mark_detected_by`
  - `HIGHLIGHTS`에 `public_id`·`user_id`·`session_id`
  - `READING_SESSIONS`에 `review_completed_at`
  - `IDEMPOTENCY_KEYS`의 `created_at`
  - cascade 설명
- `common/conventions.md`: API 표의 되짚어 보기 줄을 이 폴더로.
- `common/screens.md`: S07·S08·S09의 동작 기준을 이 폴더로.
- `work/README.md`: 옛 형식 표에서 `2026-10-30-review` 줄을 지우고 옛 폴더도 지운다.
- `server/CLAUDE.md` 패키지 구조: `event/`·`highlight/` 설명이 맞는지 확인한다.

### 이미 나간 앱

- 나간 앱이 없다. `/library`의 `pending`은 칸이 이미 있고 값만 채운다. 옛 기획의 PUT `origin`을 빼는 것도 나간 앱이 없어 깨지는 것이 없다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | REV API 다섯 개, `page_sentences`, `SESSION_CLOSED`, 다시 찍기 정리, `pending`의 review 부분 | 사람이 정함(Q1·Q2) |
| `next` | `action`, 0개면 `summary` | 사람이 정함(Q3). action이 생겨도 계약이 그대로다 |
| 완료 트랜잭션 | ADR 0013대로 | — |
| 멱등성 | ADR 0010대로, 장부는 event 모듈. 확정과 `done` 기록을 한 트랜잭션에 둔다 | 처리 뒤 따로 `done`을 쓰면 그 사이 죽을 때 장부가 `processing`에 갇힌다 |
| [위험: 동시성] 임시 저장과 완료 | PUT도 세션 행 `FOR UPDATE`, 마친 세션이면 `409 SESSION_CLOSED` | 잠그지 않고 무시하기는 완료 직전 PUT의 반영이 타이밍에 달린다. 사람이 정함(R1) (위험: 동시성) |
| [위험: 부분실패] 사진에서 나온 행 지우기 | 세 표 `ON DELETE CASCADE`, 다시 찍기는 `PhotoReplaced` 동기 리스너 | `PhotosDeleting` 이벤트 고리는 뒤에 붙는 표마다 리스너가 늘어난다. 사람이 정함(R2) (위험: 부분실패) |
| [위험: 작업유실] `registered` 사진과 완료 | 막지 않고 확정에서 뺀다 | 막으면 앱을 다시 깐 사용자가 영영 못 마친다. 사람이 정함(R3) (위험: 작업유실) |
| `ReviewCompleted` 기록 표 | 이번에는 이벤트를 내기만 한다. `event_publication` 표와 `spring-modulith-starter-jdbc`는 처음 받는 쪽이 생기는 폴더가 더한다 | Modulith는 트랜잭션 리스너가 있는 이벤트만 기록한다. 지금 표를 만들면 빈 채로 남고 테스트할 것이 없다 |
| 출처(`detectedBy`) | 서버가 페이지 문장으로 계산하고 `origin`을 받지 않는다 | 앱이 보낸 `origin`을 믿으면 해제율·채택률이 앱 버그에 흔들린다 |
| `page_sentences` 소유 | review 모듈 | photo가 가지면 photo가 문장 규칙(묶음, 추천)을 알아야 한다 |
| `highlights` 소유 | highlight 모듈, review는 `Highlights.confirm`으로 쓴다 | review가 가지면 내 문장 API가 review 안으로 들어가거나 표를 옮겨야 한다 |
| `highlights.session_id` | 둔다 | 완료 응답 다시 만들기와 책 상세 `highlightCount`가 사진을 거치지 않는다 |
| [위험: 자원소모] 직접 입력 수 | 사진당 10개 | 상한이 없으면 요청 하나로 끝없이 행을 만든다. 범위는 겹치지 않아 문장 수로 막힌다 (위험: 자원소모, 묻지 않음) |
| [위험: 자원소모] 조회 되풀이 | `queued`·`processing`일 때만 `pollAfterMs`, `ETag`·`304` | `registered`까지 주면 영영 안 올라간 사진 때문에 앱이 2초마다 끝없이 부른다 (위험: 자원소모, 묻지 않음) |
| [위험: 데이터노출] 이벤트·로그 | `ReviewCompleted`에 ID만, 문장 글은 로그·이벤트에 남기지 않는다 | 루트 CLAUDE.md (위험: 데이터노출, 묻지 않음) |
| [위험: 자원소모] 장부 청소 | 지난 줄은 없는 것으로 보고 덮어쓴다. 지우는 예약 작업은 미룬다 | 지금 쓰는 곳이 완료 하나라 쌓이는 양이 세션 수만큼이다 (위험: 자원소모, 묻지 않음) |
| 분석 전 사진의 PUT | `409 REVIEW_NOT_READY` | 문장 목록이 없어 범위를 검사할 수 없다 |
| 원본 보기 | photo 모듈, 사진 상태만 본다 | 문장 상세(S13)도 쓴다 |

- Dependencies: none

## Verify

모두 HTTP 입구와 DB로 확인한다. 워커 결과는 `acceptance.support`의 도우미가 워커처럼 `page_sentences` 행과 사진 상태를 DB에 써서 만든다. 시각은 테스트 시계로 움직인다. 아래 "표준 사진"은 문장 10개(0~9), 1·2번 형광펜 묶음(`opencv`), 6번 밑줄 묶음(`llm`), `llm_rank` 1=2번, 2=5번, 3=8번, 4=9번인 `ready` 사진이다.

- 조회 (REV-01·02·03·06)
  - V1 (REV-01) 사진 3장(`shotOrder` 3·1·2로 등록), 둘은 `ready`, 하나는 `processing` → 200, `shotOrder` 1·2·3 순, `progress {3, 2}`, `pollAfterMs: 2000`, 분석 중 사진은 빈 배열 / 셋 다 `ready` → `pollAfterMs: null`
  - V2 (REV-15) `ready` 1장 + `registered` 1장 → `pollAfterMs: null`, `registered` 사진이 `status: registered`로 나옴
  - V3 (REV-02·03) 표준 사진 → `marked`가 `[1~2 highlighter]`, `[6~6 underline]`, 글은 1·2번 원문을 공백으로 이음
  - V4 (P-REV-01) `mark_group`이 같은데 `idx` 3·4·6 → 묶음 `[3~4]`, `[6~6]`
  - V5 (REV-06, P-REV-02) 표준 사진 → `recommended`가 `[5]`, `[8]`(2번은 표시라 빠짐), `otherSentenceCount: 10 − 3 − 2 = 5` / 표시 없는 사진(순위 1=2, 2=5) → `[2]`, `[5]`
  - V6 (REV-08) `low_ocr`·`failed` 사진 → 각 `status` 그대로, `sentenceCount: 0`, 배열 비어 있음
  - V7 (REV-08) 다시 찍은 사진 → 이전 사진은 목록에 없고 새 사진이 같은 `shotOrder` 자리
  - V8 (REV-01) 같은 조회를 `If-None-Match`로 → 304 / 사이에 PUT하면 → 200, 새 `ETag`
- 다른 문장 (REV-14)
  - V9 표준 사진 → 10개 `idx` 순, `marked`는 1·2·6, `recommended`는 5·8만 `true` / 분석 전 사진 → `sentences: []`
  - V10 `replaced` 사진 → 409 `INVALID_STATE` / 같은 세션의 `ready` 사진 → 200
- 원본 보기 (REV-07)
  - V11 올린 사진 → 200, `expiresAt = 지금 + 5분`, 받은 주소로 GET하면 올린 파일 / `registered`·`replaced` 사진 → 각각 409 `INVALID_STATE`
- 임시 저장 (REV-04·05·10·13)
  - V12 (REV-04) `[1~1]`, `[2~2]`(나눔) 저장 → 200, 조회의 `draft.selections`가 그대로 두 개(합쳐지지 않음)
  - V13 (REV-13) 같은 사진에 두 번째 PUT(`[1~2]`만) → 조회 `draft`가 두 번째 것만, `review_drafts` 행 1개
  - V14 범위 `[9~9]` → 200 / `[9~10]`(문장 밖), `[3~1]`, `[1~2]`+`[2~3]`(겹침) → 각 422 `INVALID_SELECTION`, 이전 draft 그대로 / `[1~2]`+`[3~3]` → 200
  - V15 (REV-10, P-REV-04) `manualTexts` 500자 → 200 / 501자·빈 문자열 → 422 `VALIDATION_FAILED` / 10개 → 200, 11개 → 422
  - V16 `skipped: true` + `selections` 있음 → 422 / `skipped: true`만 → 200
  - V17 (CAP-06) `pageNumber: 200` → 조회의 그 사진 `pageNumber: 200` / 키 없음 → 그대로 / `null` → 지워짐 / 0 → 422
  - V18 `processing` 사진에 PUT → 409 `REVIEW_NOT_READY` / `replaced` 사진 → 409 `INVALID_STATE` / 다른 세션의 사진 ID → 404
  - V19 마친 세션에 PUT → 409 `SESSION_CLOSED`, draft 그대로
  - V20 열린 세션·사진 없이 끝난 `done` 세션에 PUT → 409 `INVALID_STATE`, `review_drafts` 행 없음 / `reviewing` 세션 → 200
  - V21 (위험: 동시성) 마지막 PUT과 완료를 동시에 × 10회 → 매번 (PUT 200이고 그 선택이 확정에 반영) 또는 (PUT 409 `SESSION_CLOSED`) 중 하나. 완료 뒤 `review_drafts`가 확정과 다른 경우는 없다
- 완료 (REV-12, ADR 0013)
  - V22 표준 사진에 draft 없이 완료 → 200, `savedCount: 2`, `sentenceCount: 3`, `next: action`. `confirmed` 2행(`[1~2] highlighter opencv`, `[6~6] underline llm`), `dismissed` 2행(추천 5·8, `none llm`). 세션 `done`, `review_completed_at` 있음
  - V23 draft `[1~1]`, `[5~5]`, `[3~3]`, 직접 입력 1개 → `confirmed` 4행: `[1~1] highlighter opencv`, `[3~3] none user`, `[5~5] none llm`, `manual user` 범위 null. `dismissed`: `[2~2] highlighter`, `[6~6] underline`, 추천 8번. `highlightIds` 순서는 1·3·5·직접 입력
  - V24 draft `[2~3]`(묶음 1~2를 넘음) → `confirmed` `[2~3] none user`, `dismissed`에 `[1~1] highlighter`·`[6~6] underline`
  - V25 draft `{ selections: [], manualTexts: [], skipped: false }` → `confirmed` 0행, `dismissed`는 두 묶음과 두 추천(기본값으로 확정하지 않음)
  - V26 `skipped` 사진 하나뿐 → `savedCount: 0`, `next: summary`, `confirmed` 0행, `dismissed`는 두 묶음과 두 추천
  - V27 `low_ocr` 사진에 직접 입력 2개 → `confirmed` 2행(`manual`), `sentenceCount: 2`
  - V28 (R3) `ready` 1장 + `registered` 1장 → 200, `registered` 사진의 행 없음 / `ready` + `queued` → 409 `REVIEW_NOT_READY`, 행 없음, 세션 `reviewing` 그대로. `processing`도 같음
  - V29 열린 세션·사진 없이 끝난 세션에 완료 → 409 `INVALID_STATE`
  - V30 사진 1장(`ready`)인 열린 세션이 6시간 지난 뒤 완료 → 200(먼저 `reviewing`으로 닫힘), 세션 `done`, `endedReason: auto` / 사진 0장 열린 세션이 6시간 지남 → 409 `INVALID_STATE`
  - V31 (ADR 0010) 같은 키로 다시 → 200, 같은 본문, `highlights` 행 수 그대로 / 같은 키, 다른 세션 → 422 `IDEMPOTENCY_KEY_REUSED`
  - V32 (ADR 0010 7번) 마친 세션에 새 키로 → 200, 첫 응답과 같은 `savedCount`·`highlightIds` 
  - V33 같은 키로 23시간 뒤 → 저장한 응답, 장부 줄의 `created_at` 그대로 / 25시간 뒤 → 200 같은 본문, 장부 줄의 `created_at`이 새 시각(덮어씀)
  - V34 (위험: 중복) 같은 키로 동시에 다섯 번 × 10회 → 각 응답은 200이거나 409 `IDEMPOTENCY_IN_PROGRESS`, 200들은 같은 본문, `confirmed` 행은 한 번 몫
  - V35 장부에 `processing` 줄을 넣어 둔 키로 완료 → 409 `IDEMPOTENCY_IN_PROGRESS`, `highlights` 행 0 / 다른 키 → 200
  - V36 사용자 A가 쓴 키를 사용자 B가 자기 세션 완료에 → 200, B의 문장은 B의 세션 것, A의 장부 줄 그대로
  - V37 (위험: 동시성) 다른 키로 동시에 다섯 번 × 10회 → 모두 200, 같은 `highlightIds`, `confirmed` 행은 한 번 몫
  - V38 `409 REVIEW_NOT_READY`를 받은 키로 분석이 끝난 뒤 다시 → 200(실패는 장부에 남지 않음)
  - V39 키 없음·UUID 아님 → 422 `VALIDATION_FAILED`, 세션 `reviewing` 그대로
  - V40 (ADR 0013) review 모듈 테스트: 완료 → `ReviewCompleted` 1개, `highlightIds`가 `confirmed` 행 ID와 같고, 문장 글을 담은 칸이 없다 / 409로 끝나면 → 0개
- 세션과 사진 (CAP-05, REV-08)
  - V41 (CAP-05) 마친 세션에 새 사진 등록 → 409 `SESSION_CLOSED`, `photoCount` 그대로 / 사진 없이 끝난 `done` 세션 → 201(CAP 그대로) / 마치기 전에 등록했던 키로 다시 → 200 같은 사진
  - V42 (REV-08) `ready` 사진에 draft 저장 뒤 다시 찍기 → 이전 사진의 `page_sentences`·`review_drafts` 행 없음, 다른 사진의 행은 그대로
  - V43 (LIB-05) 마친 세션의 책 삭제 → 204, 그 세션 사진의 `page_sentences`·`review_drafts`·`highlights` 행 없음 / 다른 책의 행은 그대로
- 서재 (REV-13)
  - V44 `reviewing` 세션 2개(사진 3장 중 draft 1장, 사진 1장) + 마친 세션 1개 → `pending` 2줄, `ended_at` 최근 순, `type: review`, `bookTitle`, `photoCount`, `remainingPhotoCount` 2와 1, `pendingTotal: 2`
  - V45 다른 사용자의 `reviewing` 세션 → 내 `pending`·`pendingTotal`에 없음 / 내 세션은 나옴
  - V46 `reviewing` 세션 21개 → `pending` 20줄, `pendingTotal: 21`
- 권한
  - V47 남의 세션에 조회·PUT·완료 → 404, 남의 draft·세션 상태 그대로 / 내 세션 → 200
  - V48 남의 사진에 다른 문장·원본 보기 → 404 / 남의 세션 경로에 내 사진 ID로 PUT → 404
- 로그인 필요
  - V49 다섯 API 모두 토큰 없음 → 401 `UNAUTHORIZED`
- 모듈 경계
  - V50 review → photo·session·highlight·event, library → review 방향만 있다. session·photo·highlight·event는 review를 모른다(ADR 0008 검사)

## Deferred

- `ReviewCompleted`를 받는 쪽과 `event_publication` 표, `spring-modulith-starter-jdbc`: 처음 받는 쪽(highlights 임베딩 또는 action)의 폴더. ADR 0013대로 한다
- 완료 뒤 늦게 올라온 `registered` 사진: 분석은 되지만 확정되지 않는다. 실제로 보이면 정리나 안내를 정한다(R3)
- `idempotency_keys` 지우는 예약 작업: 이벤트 수집이나 해보기 저장이 장부를 쓰기 시작할 때
- `pending`의 `type: action` 줄: action
- 내 문장 API, `highlightCount`, `recentHighlights`, `embedding`: highlights
- `page_sentences`에 실제로 쓰는 워커와 표시 판별·추천 실험: 워커
- 펼침 비율, 해제율·채택률 집계: 이벤트 모듈과 지표 작업
