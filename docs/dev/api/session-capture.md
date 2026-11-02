# 독서 세션과 사진 업로드 API

- 기획 문서: [`product/features/session-capture.md`](../../product/features/session-capture.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)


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
  W->>Q: 결과 저장 + 작업 완료(한 트랜잭션, ADR 0012)
  Note over App,API: 독서 끝 후, 되짚어 보기 화면에서
  App->>API: GET /sessions/{id}/review (분석 중인 사진이 있을 때만 2초 폴링)
```

독서 중에는 분석 결과를 기다리지 않습니다. 찍은 사진 수는 앱이 직접 세고, 폴링은 독서를 끝낸 뒤 되짚어 보기 화면에서만 합니다. 모든 사진이 끝나거나 화면을 떠나면 멈춥니다(자세한 규칙은 되짚어 보기 섹션).

## POST /sessions

`{ "bookId": "bk_..." }` → `201` + 세션. 이미 열린 세션이 있으면 `409 SESSION_ALREADY_OPEN` + `details: { "sessionId": "se_...", "bookId": "bk_..." }`. 앱 화면에서는 생기지 않는 경우다(독서 중엔 서재로 나갈 수 없음). 기기 두 대 등에서 생기면 앱은 `details.sessionId`의 독서 중 화면으로 이동한다(P-SES-01).

## GET /sessions/{sessionId} · POST /sessions/{sessionId}/end

```json
{ "id": "se_7h2m...", "bookId": "bk_...", "status": "open", "startedAt": "...", "lastActivityAt": "...", "endedAt": null, "photoCount": 3, "readSeconds": null }
```

- `end`는 `{ "endedAt": "..." }`(앱의 시각, 없으면 서버 시각)를 받고, 사진이 있으면 `status: "reviewing"`, 없으면 `"done"`으로 바꾼다. 이미 끝난 세션에 다시 부르면 현재 상태를 그대로 돌려준다(멱등).
- 서버는 **시작 후 6시간**이 지난 `open` 세션을 스케줄러로 같은 처리를 한다. `endedAt = startedAt + 6시간`이고 읽은 시간은 그대로 6시간이다. 활동 시각은 따지지 않는다(SES-04, P-SES-02, 2026-10-30 바꿈).
- 다 읽은 책(`finished`)으로 `POST /sessions`를 부르면 그 책을 `reading`으로 되돌리고 세션을 만든다(SES-01, LIB-06). 끝내지 않은 되짚어 보기(`reviewing`)가 있어도 새 세션은 만들 수 있다. 막는 것은 `open` 세션뿐이다.

## POST /sessions/{sessionId}/photos

```json
// 요청 (Idempotency-Key: 1f0c...)
{ "shotOrder": 4, "pageNumber": 158, "contentType": "image/jpeg", "byteSize": 812345, "blurScore": 0.82, "replacesPhotoId": null }

// 201 응답
{ "photoId": "ph_3n8x...", "uploadUrl": "https://storage...", "uploadHeaders": { "Content-Type": "image/jpeg" }, "expiresAt": "..." }
```

- 앱은 썸네일이 사라진 뒤(저장 확정 뒤)에 등록한다. 썸네일이 떠 있는 동안의 다시 찍기는 기기 안에서 끝난다(CAP-02).
- `pageNumber`는 선택(CAP-06). 긴 변 2048px JPEG, 최대 8MB. 넘으면 `413 PHOTO_TOO_LARGE`.
- 되짚어 보기에서 다시 찍을 때는 `replacesPhotoId`를 보낸다. 새 사진은 같은 `shotOrder` 자리를 이어받고, 새 사진 분석이 끝나면 이전 사진은 `replaced` 상태로 남기고(`replaced_by`에 새 사진), 그 사진의 분석 결과(페이지 문장, 임시 저장)는 지운다. 원본 파일은 뒤에서 지운다(REV-08). 되짚어 보기에는 새 사진이 바로 그 자리에 분석 중으로 보이고 이전 사진은 숨긴다(결정 D12). 세션이 `reviewing`일 때도 허용한다.
- 세션당 50장을 넘으면 `409 PHOTO_LIMIT_REACHED`(P-CAP-04). 다시 찍기로 교체된 사진은 세지 않는다(결정 D12).
- **끝난 세션에 늦게 온 사진(CAP-05)**: 오프라인에 쌓였던 사진은 세션이 끝난 뒤에 올 수 있다. `reviewing` 세션은 새 사진도 받는다(`replacesPhotoId`가 없어도). 사진 0장으로 `done`이 된 세션(사용자가 끝냈거나 자동 종료)에 사진이 오면 받고 세션을 `reviewing`으로 되돌린다. 되짚어 보기를 마친 세션(`review/complete` 이후)에만 `409 SESSION_CLOSED`를 준다. 앱은 안 올라간 사진이 있으면 마치기를 막으므로(REV-15) 정상 흐름에서는 생기지 않는다.
- 같은 `Idempotency-Key`로 다시 오면 같은 `photoId`와 새 `uploadUrl`을 준다. 키와 요청 지문은 사진 행에 저장돼 사진이 있는 한 기억되므로(같은 키에 다른 본문이면 `422 IDEMPOTENCY_KEY_REUSED`), 오프라인에서 며칠 쌓여 있던 사진을 나중에 보내도 두 번 저장되지 않는다(CAP-05, [ADR 0010](../decisions/0010-idempotency.md)).
- **앱에서 하는 전처리**: HEIC를 JPEG(품질 0.7\~0.8)로 바꾸고 긴 변 2048px로 줄인다. 페이지 영역 찾기·기울기 보정(Vision 문서 영역 인식)과 흐림 검사도 앱에서 하고, 점수는 `blurScore`로 보낸다(CAP-03). 보정 전 원본은 올리지 않는다.
- **(실험) `clientOcr`**: 선택 항목. 앱이 Vision으로 인식한 글자와 위치를 같이 보낼 수 있다. `{ "engine": "apple-vision", "engineVersion": "iOS 26.0", "lines": [ { "text": "...", "bbox": [0.08, 0.21, 0.84, 0.03], "confidence": 0.94 } ] }`(bbox는 사진 대비 0\~1 비율). MVP 서버는 이 값을 저장만 하고 자체 OCR을 그대로 돌린다. 두 결과를 비교해 서버 OCR을 건너뛸지 정한다(열린 질문).

## POST /photos/{photoId}/uploaded

본문 없음 → `202 { "photoId": "ph_...", "status": "queued" }`. 서버는 저장소에 파일이 있는지 확인하고(`409 UPLOAD_NOT_FOUND`), 분석 작업을 등록한다. 이미 등록됐으면 현재 상태를 그대로 돌려준다. 세션의 `lastActivityAt`도 이때 갱신된다(기록용. 자동 종료 판단에는 쓰지 않는다).

## PATCH /photos/{photoId}

`{ "pageNumber": 158 }`(1\~9999, `null`이면 지움). 문장 상세(S13)에서 쪽수를 고칠 때 부른다. 쪽수는 사진에 있으므로 같은 사진에서 나온 문장의 쪽수가 함께 바뀐다. 되짚어 보기 중에는 임시 저장(`PUT …/review/photos/{photoId}`)의 `pageNumber`로 보낸다(CAP-06).
