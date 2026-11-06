# Spec: 사진 등록, 업로드, 분석 작업 등록

intent: [intent.md](intent.md) · previous: 옛 기획 [`2026-10-30-session-capture`](../2026-10-30-session-capture/spec.md)의 CAP-01~06·P-CAP-01~06, [`2026-11-05-session-reading`](../2026-11-05-session-reading/spec.md)
depends: none
roadmap: 4

이 폴더가 CAP의 기준 문서다. 화면 동작(썸네일, 흐림 경고, 기기 안 보관 P-CAP-01·02·05·06)은 옛 기획 그대로 앱 몫이다. 큐 계약은 ADR [0011](../../dev/decisions/0011-job-queue-lease.md)·[0012](../../dev/decisions/0012-worker-writes-db.md).

## Design

### 흐름

```
앱 ── POST /sessions/{id}/photos (Idempotency-Key) ──▶ 서버: 세션 잠금 → 검사 → 사진 행(registered)
   ◀── photoId, uploadUrl(10분) ──
앱 ── PUT uploadUrl (JPEG) ──▶ 저장소
앱 ── POST /photos/{id}/uploaded ──▶ 서버: HEAD(트랜잭션 밖) → 사진 queued + 작업 행(한 트랜잭션)
   ◀── 202 queued ──
워커: 작업 가져가기·결과 쓰기는 ADR 0011·0012 (워커 분석 폴더)
```

### 사진 한 장의 모양

```json
{ "photoId": "ph_3n8x...", "sessionId": "se_7h2m...", "shotOrder": 4, "pageNumber": 158, "status": "queued" }
```

- `status`: `registered`·`queued`·`processing`·`ready`·`low_ocr`·`failed`·`replaced`. 이번에 서버가 쓰는 것은 `registered`·`queued`·`replaced`뿐이다. 나머지는 워커가 쓴다.
- 상태 그림은 [`conventions.md`](../../common/conventions.md) "상태 값"을 고친다: `replaced`는 `replaced`가 아닌 모든 상태에서 갈 수 있다(다시 찍기).

### POST /sessions/{sessionId}/photos (CAP-01, CAP-05, P-CAP-04, REV-08)

```json
// 요청 (Idempotency-Key: <UUID>)
{ "shotOrder": 4, "pageNumber": 158, "contentType": "image/jpeg", "byteSize": 812345,
  "blurScore": 0.82, "replacesPhotoId": null, "clientOcr": null }

// 201 (처음) · 200 (같은 키로 다시)
{ "photoId": "ph_...", "uploadUrl": "https://...", "uploadHeaders": { "Content-Type": "image/jpeg" },
  "expiresAt": "...", "photo": { ...사진 한 장 } }
```

- **검사** (어긋나면 `422 VALIDATION_FAILED`, `details.fields`)
  - `Idempotency-Key`: 반드시 있고 UUID 모양이어야 한다.
  - `shotOrder`: 1~9999. `pageNumber`: 선택, 1~9999. `contentType`: `image/jpeg`만.
  - `byteSize`: 1 이상. 8MB를 넘으면 `413 PHOTO_TOO_LARGE`.
  - `blurScore`: 선택, 0~1.
  - `clientOcr`: 선택인 JSON 객체. 직렬화해서 256KB를 넘으면 422다. 내용은 검사하지 않고 그대로 저장한다(실험, `open-questions.md`).
- **같은 키** (ADR 0010, 세션 검사보다 먼저 본다)
  - (사용자, 키)의 사진이 이미 있으면, 지문이 같을 때 그 사진에 새 업로드 주소를 붙여 `200`을 준다. 세션이 그 사이 끝났어도 같다.
  - 지문이 다르면 `422 IDEMPOTENCY_KEY_REUSED`.
  - 같은 키가 동시에 오면 유일 인덱스가 하나만 넣는다. 진 쪽은 트랜잭션을 되돌리고 이긴 사진을 읽어 `200`을 준다.
- **한 트랜잭션**
  1. session의 `Sessions.addPhoto(userId, sessionPublicId, replacing)`: 세션 행 `FOR UPDATE` → 만료 닫기(SES-04).
     - 남의 세션이나 없는 세션이면 `404 NOT_FOUND`.
     - 새 사진(`replacing = false`)인데 `photo_count`가 50 이상이면 `409 PHOTO_LIMIT_REACHED`(P-CAP-04, `max-photos-per-session`). 아니면 `photo_count + 1`.
     - 다시 찍기면 세지 않는다.
     - `done`이고 `photo_count`가 0이었으면 `reviewing`으로 바꾼다(CAP-05). `ended_at`·`ended_reason`은 그대로 둔다.
     - `open`·`reviewing`은 상태를 그대로 둔다.
  2. 다시 찍기(`replacesPhotoId`가 있음): 이전 사진 행 `FOR UPDATE`.
     - 이 세션의 사진이 아니면 `404 NOT_FOUND`. 이미 `replaced`면 `409 INVALID_STATE`.
     - 새 사진은 이전 사진의 `shotOrder`를 이어받는다(요청의 `shotOrder`는 쓰지 않는다).
  3. 사진 행을 넣는다: `registered`, `storage_key = photos/<photoId>.jpg`.
     - 같은 세션에 같은 `shotOrder`의 살아 있는(`replaced`가 아닌) 사진이 있으면 부분 유일 인덱스에 걸린다. 그러면 트랜잭션을 되돌리고 `409 INVALID_STATE`.
  4. 다시 찍기면 이전 사진을 `replaced`로 바꾸고 `replaced_by`를 새 사진으로 둔다. 이전 사진의 작업 행을 지우고(분석 중이었으면 워커의 쓰기가 0행으로 버려진다, ADR 0011), 이전 원본의 키를 `storage_deletions`에 넣는다.
- **업로드 주소**
  - 커밋 뒤에 서명만 하고 저장소는 부르지 않는다.
  - `PUT`, 서명에 `Content-Type: image/jpeg`와 `Content-Length: byteSize`를 넣는다. 크기가 다른 파일은 저장소가 거절한다.
  - 유효 시간은 10분(`photo-upload-url-ttl`).
- 세션의 상태는 `reviewing`이든 사진 0장 `done`이든 사진을 받는다(CAP-05). 되짚어 보기를 마친 세션의 `409 SESSION_CLOSED`는 review가 `review/complete`와 함께 넣는다.

### POST /photos/{photoId}/uploaded (CAP-04)

본문 없음 → `202 { ...사진 한 장 }`.

- 남의 사진·없는 사진은 `404 NOT_FOUND`. `replaced`면 `409 INVALID_STATE`.
- `registered`가 아니면 아무것도 하지 않고 지금 상태를 준다(멱등). 이때는 저장소를 부르지 않는다.
- `registered`이면:
  1. 트랜잭션 밖에서 저장소에 HEAD를 보낸다. 파일이 없거나 크기가 `byteSize`와 다르면 `409 UPLOAD_NOT_FOUND`.
  2. 한 트랜잭션에서 사진 행 `FOR UPDATE` → 아직 `registered`면 `queued`, `uploaded_at`을 찍고, job의 `JobQueue`로 `analyze_photo` 작업을 넣는다(`queued`, `attempts = 0`, `run_after = 지금`). 그 사이 바뀌었으면 지금 상태를 준다.
- 동시에 두 번 와도 사진 행 잠금과 유일 인덱스(사진당 `analyze_photo` 하나) 때문에 작업은 하나다.

### PATCH /photos/{photoId} (CAP-06)

`{ "pageNumber": 158 }`(1~9999, `null`이면 지움) → `200 { ...사진 한 장 }`.

- `pageNumber`가 없으면 아무것도 바꾸지 않는다(PATCH 규칙). 범위 밖이거나 숫자가 아니면 `422 VALIDATION_FAILED`.
- 남의 사진은 `404 NOT_FOUND`, `replaced`면 `409 INVALID_STATE`. 세션 상태는 따지지 않는다(문장 상세 S13에서도 고친다).

### 세션 쪽 바뀌는 것 (SES-02·03·04)

- `photoCount` = `reading_sessions.photo_count`. 살아 있는 사진 수이고, 아직 안 올라간 `registered`도 센다. `GET /sessions/{id}`와 `/library`의 `openSession`이 이 값을 준다.
- 끝내기: `photo_count > 0`이면 `reviewing`, 아니면 `done`. `endedReason`·`readSeconds` 규칙은 그대로다. `reviewing`인 세션에 다시 끝내기를 부르면 지금 값을 준다(멱등).
- 자동 종료 UPDATE: `status = CASE WHEN photo_count > 0 THEN 'reviewing' ELSE 'done' END`. 나머지는 그대로다.
- 옛 응답의 `lastActivityAt`은 넣지 않는다.

### 책 지우기 (LIB-05)

- session의 `BookDeleted` 리스너는 그 책의 세션을 지우기 직전에, 같은 트랜잭션에서 `SessionsDeleting(sessionIds)` 이벤트를 낸다.
- photo가 그 이벤트를 받아 처리한다: 그 세션들의 작업 행을 지우고, 사진의 저장소 키를 `storage_deletions`에 넣고, 사진 행을 지운다.
- 열린 세션이 있어 409로 되돌아가면 셋 모두 남는다.
- 분석 중이던 작업은 행이 사라졌으므로 워커의 쓰기가 0행이 되어 버려진다(ADR 0011·0012).

### 저장소 파일 지우기

- `storage_deletions`(키, 시도 횟수, 마지막 오류)에 넣는 것은 지우는 쪽 트랜잭션 안에서 한다.
- 서버 예약 작업이 `storage-deletion-interval`(기본 5분)마다 돈다. `SKIP LOCKED`로 최대 `storage-deletion-batch`(기본 100)줄을 집고, 저장소 DELETE가 되면 줄을 지운다. 실패하면 시도 횟수와 오류 종류만 남기고 다음에 다시 한다.
- 저장소 DELETE는 없는 키에도 성공이라 두 번 돌아도 같다. 서버가 여러 대여도 `SKIP LOCKED`로 나눠 갖는다.
- 계정 정리 폴더가 이 표를 그대로 쓴다.

### 데이터

새 마이그레이션 `V8__photos_and_jobs.sql`.

- `reading_sessions`에 `photo_count int NOT NULL DEFAULT 0`을 더한다(상수 기본값이라 테이블을 다시 쓰지 않는다).
- `page_images`

| 칸 | 뜻 |
| --- | --- |
| `id`, `public_id` | `ph_`, 유일 |
| `user_id` | FK `users`. 꼬리표 유일과 "누구의 것" 조건 |
| `session_id` | FK `reading_sessions` |
| `shot_order`, `page_number`(null 가능) | |
| `status` | 위 일곱 값 |
| `storage_key`, `content_type`, `byte_size` | |
| `blur_score`, `client_ocr`(jsonb), `ocr_confidence` | 모두 null 가능. `ocr_confidence`는 워커가 쓴다 |
| `replaced_by` | FK `page_images`, null 가능 |
| `idempotency_key`, `request_hash` | `(user_id, idempotency_key)` 유일 |
| `uploaded_at`(null 가능), `created_at`, `updated_at` | |

  - 부분 유일 인덱스 `(session_id, shot_order) WHERE status <> 'replaced'`.
- `processing_jobs`: `id`, `job_type`, `image_id`(FK `page_images`), `status`(`queued`·`processing`·`done`·`failed`), `attempts`, `run_after`, `locked_until`, `last_error`, `created_at`, `updated_at`.
  - 부분 유일 인덱스 `(image_id) WHERE job_type = 'analyze_photo'`.
  - 가져가기 인덱스 `(run_after) WHERE status = 'queued'`, `(locked_until) WHERE status = 'processing'`.
  - `highlight_id`는 `embed_highlight`를 만드는 폴더가 더한다.
- `storage_deletions`: `id`, `storage_key`, `attempts`, `last_error`, `created_at`.

### 설정

| 키 | 기본 | 앱에 | 뜻 |
| --- | --- | --- | --- |
| `chaekmeokja.policies.max-photos-per-session` | 50 (있음) | 예 | P-CAP-04 |
| `chaekmeokja.policies.photo-max-bytes` | `8MB` | 아니오 | 넘으면 413 |
| `chaekmeokja.policies.photo-upload-url-ttl` | `10m` | 아니오 | 업로드 주소 유효 시간 |
| `chaekmeokja.policies.photo-client-ocr-max-bytes` | `256KB` | 아니오 | `clientOcr` 상한 |
| `chaekmeokja.policies.storage-deletion-interval` | `5m` | 아니오 | 파일 지우기 주기 |
| `chaekmeokja.policies.storage-deletion-batch` | 100 | 아니오 | 한 번에 지우는 수 |
| `chaekmeokja.storage.*` | `.env`의 `S3_*` | — | 주소, 버킷, 키(ADR 0018) |

### 정책 (옛 기획에서 옮김)

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-CAP-01 | 촬영 썸네일 표시 시간 | 2.5초 | 다시 찍기를 누를 여유는 주되 다음 촬영을 막지 않는다(앱) |
| P-CAP-02 | 흐림 판정 | 기기에서 선명도 점수가 기준 미만이면 경고. 기준값은 시험 촬영으로 | 서버까지 가기 전에 바로 다시 찍게 한다(앱) |
| P-CAP-03 | 업로드 재시도 | 연결 복구 시 자동, 사진마다 클라이언트 키로 중복 방지 | 같은 사진이 두 번 저장되지 않게(ADR 0010) |
| P-CAP-04 | 세션당 사진 수 | 최대 50장, 다시 찍기로 바뀐 사진은 세지 않음 | 되짚어 보기가 끝없이 길어지지 않게 |
| P-CAP-05 | 사진 앱 저장 | 하지 않는다. 설정도 없다 | 앨범에 책 페이지가 쌓이지 않고 권한도 필요 없다(앱) |
| P-CAP-06 | 기기 안 사진 보관 | 앱 전용 폴더, 업로드 후 30일 또는 500MB | 방금 찍은 사진은 서버에서 다시 받지 않는다(앱) |

### 모듈

- `photo`(새 모듈): `page_images`, `storage_deletions`, 사진 API 셋, `SessionsDeleting` 리스너, 파일 지우기 예약 작업, 저장소 감싸기(`PhotoStorage`: 서명, HEAD, DELETE).
- `job`(새 모듈): `processing_jobs`, `JobQueue`(`enqueueAnalyzePhoto(imageId)`, `cancelFor(imageId)`). 가져가기는 워커가 한다.
- `session`: `photo_count`, `Sessions.addPhoto`, 끝내기·자동 종료의 `reviewing`, `SessionsDeleting` 이벤트.
- 의존: photo → session, photo → job, library → session → book. 거꾸로는 없다(ADR 0008 검사).

### 같이 고칠 문서

- `common/data-model.md`: `PAGE_IMAGES`(`public_id`, `user_id`, `content_type`, `byte_size`, `uploaded_at`), `PROCESSING_JOBS`(`highlight_id`는 나중), `READING_SESSIONS`(`photo_count`, `last_activity_at` 지움), `STORAGE_DELETIONS` 새로.
- `common/conventions.md`: 사진 상태 그림의 `replaced` 화살표, API 표의 사진 줄을 이 폴더로.
- `common/screens.md`: S06의 기준을 이 폴더로.
- `server/CLAUDE.md` 패키지 구조: `photo/`·`job/` 설명이 맞는지 확인한다.
- `work/README.md`: 옛 형식 표에서 `2026-10-30-session-capture` 줄을 지운다. 옛 폴더도 지운다(SES·CAP 모두 옮겨짐).
- `dev/roadmap.md` 4번: CAP 상태.

### 이미 나간 앱

- 나간 앱이 없다. 세션 응답의 `photoCount`는 칸이 이미 있고 값만 채운다.

## Decisions

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 범위 | CAP-01·04·05·06, P-CAP-04, 다시 찍기 등록, 세션의 `reviewing`, 책 지우기의 사진 | 워커 분석·`page_sentences`는 워커 폴더, 계정 완전 삭제는 별도 폴더(전 모듈에 걸침) |
| `clientOcr` | 256KB 상한으로 저장만 | 비교 실험은 첫 사진부터 데이터가 필요하다 |
| [위험: 외부호출] 파일 지우기 | `storage_deletions` 표 + 예약 작업, `SKIP LOCKED` | 커밋 뒤 바로 지우기는 실패하면 고아 파일이 영원히 남는다. 예약 작업 안의 저장소 호출은 트랜잭션 안에 있지만, 지우기는 다시 해도 같아서 받아들인다 |
| [위험: 동시성] 다시 찍기 시점 | 등록 때 이전 사진을 잠그고 `replaced`, 이전 작업 지우기 | 업로드 완료 때 바꾸면 그 사이 두 장이 같은 자리에 있다. 워커가 바꾸면 ADR 0012와 어긋난다 |
| [위험: 동시성] 50장과 상태 전이 | 세션 행 `FOR UPDATE` 뒤 세기·상태 바꾸기 | 조건부 UPDATE만 쓰면 `done → reviewing`과 끝내기를 따로 맞춰야 한다 |
| [위험: 동시성] 같은 자리 두 장 | `(session_id, shot_order)` 부분 유일 인덱스, 409 | 앱이 정하는 값이라 서버가 덮어쓰면 버그가 숨는다 |
| [위험: 변경] 사진 수를 누가 아나 | session의 `photo_count`, photo가 `Sessions.addPhoto`로 늘림 | session이 photo를 부르면 순환한다 |
| [위험: 외부호출] 업로드 확인 | 서명에 길이·타입, 완료 때 트랜잭션 밖 HEAD로 있음·크기 | 있는지만 보면 등록 때 거짓 `byteSize`로 큰 파일을 올릴 수 있다. HEAD를 트랜잭션 안에서 하면 저장소가 느릴 때 DB 연결을 잡는다 |
| [위험: 중복] 같은 키 동시 등록 | `(user_id, idempotency_key)` 유일, 진 쪽은 이긴 사진을 200으로 | ADR 0010의 자원 재사용. 처리 중 409는 사진 등록에서 쓰지 않는다(장부가 없다) |
| 책 지우기와 사진 | session이 `SessionsDeleting`을 내고 photo가 받음 | photo가 `BookDeleted`를 직접 받으면 리스너 순서(`@Order`)에 기대야 한다 |
| `lastActivityAt` | 넣지 않음 | 읽는 곳이 없다 |

- Dependencies: `software.amazon.awssdk:s3` (presigned URL, HEAD, DELETE. presigner 포함). 테스트 저장소는 기존 Testcontainers로 `chrislusf/seaweedfs:4.50`을 띄운다(새 의존성 없음)

## Verify

모두 HTTP 입구와 DB로 확인한다. 저장소는 테스트용 SeaweedFS에 실제로 올린다. 시각은 테스트 시계(`Clock`)로 움직인다.

- 등록 (CAP-01)
  - V1 열린 세션에 등록 → 201, 응답 모양, `photo.status: registered`, `expiresAt = 지금 + 10분`. `GET /sessions/{id}`의 `photoCount: 1`. 받은 `uploadUrl`로 `byteSize` 그대로 PUT → 성공
  - V2 받은 주소로 `byteSize`와 다른 크기를 PUT → (저장소가 거절하든 받든) `uploaded` → 409 `UPLOAD_NOT_FOUND`, 작업 없음 / 같은 크기 → 202
  - V3 `byteSize` 8MB → 201 / 8MB + 1 → 413 `PHOTO_TOO_LARGE`
  - V4 키 없음·UUID 아님, `shotOrder` 0, `contentType: image/png`, `blurScore` 1.5, `clientOcr` 256KB 초과 → 각각 422 `VALIDATION_FAILED`, 사진 행 없음 / `clientOcr` 작은 객체 → 201, 그대로 저장
- 같은 키 (CAP-05, P-CAP-03)
  - V5 같은 키·같은 본문으로 다시 → 200, 같은 `photoId`, 다른 `uploadUrl`, `photoCount` 그대로 1, 사진 행 1개
  - V6 같은 키·다른 본문 → 422 `IDEMPOTENCY_KEY_REUSED` / 다른 사용자가 같은 키 → 201(별개)
  - V7 같은 키로 동시에 다섯 번 × 10회 → 201 하나와 200 넷, 모두 같은 `photoId`, 사진 행 1개, `photoCount: 1`
  - V8 세션을 끝낸 뒤 같은 키로 다시 → 200, 같은 `photoId`
- 늦게 온 사진 (CAP-05)
  - V9 사진 1장 있는 세션 끝 → `reviewing`. 그 뒤 새 사진 등록 → 201, `reviewing` 그대로, `photoCount: 2`
  - V10 사진 0장으로 끝난 세션(`done`, `user`)에 등록 → 201, 세션 `reviewing`, `endedAt`·`endedReason`·`readSeconds` 그대로
  - V11 6시간 지난 열린 세션(사진 0장)에 등록 → 201, 세션 `reviewing`, `endedReason: auto`, `readSeconds: 21600`
- 50장 (P-CAP-04)
  - V12 50장 있는 세션에 51번째 → 409 `PHOTO_LIMIT_REACHED`, `photoCount: 50` / 49장에서 → 201
  - V13 50장 중 하나를 다시 찍기 → 201, `photoCount: 50`
  - V14 49장 있는 세션에 서로 다른 키로 동시에 다섯 장 × 10회 → 201 하나, 409 넷, 살아 있는 사진 50
  - V15 같은 세션에 다른 키, 같은 `shotOrder` → 409 `INVALID_STATE`, `photoCount` 그대로 / 다른 `shotOrder` → 201
- 다시 찍기 (REV-08)
  - V16 `ready`가 아닌 `queued` 사진을 다시 찍기 → 201, 새 사진 `shotOrder`가 이전 것, 이전 사진 `replaced`·`replaced_by` 새 사진, 이전 사진의 작업 행 없음, 이전 키가 `storage_deletions`에 있음
  - V17 이미 `replaced`인 사진을 다시 찍기 → 409 `INVALID_STATE`, 사진 수 그대로
  - V18 같은 이전 사진을 서로 다른 키로 동시에 두 번 × 10회 → 201 하나, 409 하나, 그 자리의 살아 있는 사진 1장
  - V19 다른 세션의 사진 ID로 `replacesPhotoId` → 404 `NOT_FOUND`
- 업로드 완료 (CAP-04)
  - V20 올린 뒤 `uploaded` → 202, `status: queued`, `analyze_photo` 작업 1개(`queued`, `attempts: 0`) / 올리지 않고 → 409 `UPLOAD_NOT_FOUND`, `registered` 그대로, 작업 없음
  - V21 `uploaded` 두 번 → 둘 다 202, 작업 1개 / 동시에 다섯 번 × 10회 → 모두 202, 작업 1개
  - V22 `replaced` 사진에 `uploaded` → 409 `INVALID_STATE`, 작업 없음
- 쪽수 (CAP-06)
  - V23 `pageNumber: 200` → 200, 바뀜 / `null` → 지워짐 / 본문에 `pageNumber` 없음 → 그대로 / 0·10000·문자 → 422
  - V24 `replaced` 사진 → 409 `INVALID_STATE`
- 세션 (SES-02·03·04)
  - V25 사진 2장 있는 열린 세션 끝 → 200, `reviewing`, `endedReason: user`, `photoCount: 2` / 0장 → `done`. 다시 끝 → 같은 값
  - V26 사진 1장 있는 세션이 6시간 지남 → `GET /sessions/{id}`가 `reviewing`, `endedReason: auto` / 0장 → `done`
  - V27 `GET /library`의 `openSession.photoCount`가 등록한 수(다시 찍기는 세지 않음)
  - V28 열린 세션 끝과 사진 등록을 동시에 × 10회 → 매번 세션은 `reviewing`이거나 사진이 등록되지 않고 `done`이다. `done`이면서 사진이 있는 세션은 없다
- 책 지우기 (LIB-05)
  - V29 사진 2장(하나는 `queued`)인 끝난 세션의 책 삭제 → 204, 사진 행·작업 행 없음, 두 키가 `storage_deletions`에 있음 / 열린 세션이 있는 책 → 409 `BOOK_HAS_OPEN_SESSION`, 사진·작업·`storage_deletions` 그대로
  - V30 파일 지우기 예약 작업이 돈 뒤(테스트 설정은 짧은 주기) → 저장소에 두 파일 없음, `storage_deletions` 빔 / 없는 키 줄 → 그래도 지워짐
- 권한
  - V31 남의 세션에 등록 → 404, 그 세션 `photoCount` 그대로 / 내 세션 → 201
  - V32 남의 사진에 `uploaded`·PATCH → 404, 상태·쪽수 그대로 / 없는 사진 ID → 404
- 로그인 필요
  - V33 세 API 모두 토큰 없음 → 401 `UNAUTHORIZED`
- 모듈 경계
  - V34 photo → session, photo → job 방향만 있고, session·job은 photo를 모른다(ADR 0008 검사)

## Deferred

- `409 SESSION_CLOSED`(되짚어 보기를 마친 세션): review가 `review/complete`·`review_completed_at`과 함께
- 다시 찍기 때 이전 사진의 결과(`page_sentences`)·임시 저장(`review_drafts`) 지우기: 그 표를 만드는 폴더가 이번 다시 찍기 경로에 더한다
- `page_sentences` 표, 큐 가져가기와 결과 쓰기: 워커 분석 폴더
- 지운 계정의 완전 삭제(P-DATA-01)와 `AccountDeleted`: 별도 폴더. `storage_deletions`를 쓴다
- `registered`로 오래 남은 사진(앱을 지워 끝내 안 올라옴)의 정리: 실제로 보이면. 지금은 세션·책과 함께 지워진다
- `storage_deletions`에서 계속 실패하는 줄 알림: 실제로 보이면
- 원본 사진 보기 주소: review
