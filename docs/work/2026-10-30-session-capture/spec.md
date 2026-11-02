# Spec: 독서 세션과 촬영

intent: [intent.md](intent.md) · 기준: [`conventions.md`](../../common/conventions.md), [`data-model.md`](../../common/data-model.md)

새로: SES-01, SES-02, SES-03, SES-04, CAP-01, CAP-02, CAP-03, CAP-04, CAP-05, CAP-06, P-SES-01, P-SES-02, P-CAP-01, P-CAP-02, P-CAP-03, P-CAP-04, P-CAP-05, P-CAP-06

> 2026-10-30 기획을 옮긴 것이다([ADR 0024](../../dev/decisions/0024-work-folders.md)). 아래 두 절은 옛 `docs/product/features/session-capture.md`와 `docs/dev/api/session-capture.md`를 링크 대상만 고쳐 그대로 옮겼다.

## 요구사항 (옛 product/features/session-capture.md)

# 독서 세션과 촬영

책을 펴는 순간부터 덮는 순간까지가 하나의 세션. 촬영은 흐름을 끊지 않는 게 최우선.

- 개발 문서: [`dev/api/session-capture.md`](spec.md)
- ID와 표기 규칙: [`README.md`](../README.md)

## 사용자 스토리와 완료 기준

| ID | 화면 | 사용자 스토리 | 완료 기준 |
| --- | --- | --- | --- |
| SES-01 | S03 → S05 | 사용자는 책을 골라 독서를 시작할 수 있다 | 독서 시작을 누르면 책 고르기 시트가 뜬다. 마지막으로 읽은 책이 맨 위, 읽는 중인 책은 최근 순, 그 아래 "다 읽은 책 N"이 접힌 채로 있고(펼치면 목록), 맨 아래에 "새 책 추가"가 있다. 책이 하나도 없으면 바로 책 추가(S04)로 가고, 추가하면 곧바로 시작한다. 다 읽은 책으로 시작하면 그 책은 다시 "읽는 중"이 된다. 책을 고르면 세션이 만들어지고 타이머가 돈다. 끝내지 않은 되짚어 보기가 있어도 새 독서를 시작할 수 있다(REV-13). 한 사용자는 동시에 세션 하나만 가질 수 있다. 독서 중 화면(S05)은 "독서 끝" 말고는 나가는 방법이 없다. 진행 중인 세션이 있으면 앱을 열 때 바로 S05로 간다(P-SES-01) |
| SES-02 | S05 | 사용자는 읽는 중에 찍은 사진 수와 읽은 시간을 본다 | 사진 수는 촬영 즉시 1 늘어난다. 앱을 내려도 시간은 시작 시각 기준으로 계산된다 |
| SES-03 | S05 | 사용자는 독서를 끝낼 수 있다 | 끝내기를 누르면 세션이 닫히고, 사진이 1장 이상이면 되짚어 보기로, 0장이면 "오늘 N분 읽었어요" 요약 후 서재로 간다 |
| SES-04 | — | 끝내기를 잊은 세션은 저절로 닫힌다 | 시작 후 정해진 시간이 지나면 서버가 세션을 닫는다. 읽은 시간은 시작부터 닫힌 시각까지(타이머 그대로)로 기록한다. 다음에 앱을 열면 되짚어 보기를 이어 갈 수 있다(P-SES-02) |
| CAP-01 | S06 | 사용자는 카메라로 페이지를 찍을 수 있다 | 셔터를 누르면 찍은 사진이 썸네일로 잠깐 보이고 저절로 저장된다. 따로 확인 버튼은 없다(P-CAP-01) |
| CAP-02 | S06 | 사용자는 방금 찍은 사진을 바로 다시 찍을 수 있다 | 썸네일이 떠 있는 동안 다시 찍기를 누르면 그 사진은 버려지고 새로 찍은 사진이 같은 순서 자리에 들어간다 |
| CAP-03 | S06 | 흐린 사진은 찍자마자 알려 준다 | 기기에서 흐림을 판단해 기준보다 흐리면 경고 카드(다시 찍기 · 그대로 쓰기)를 띄운다. 괜찮은 사진에는 아무것도 띄우지 않는다(P-CAP-02) |
| CAP-04 | S06 | 사진은 뒤에서 올라간다 | 저장된 사진은 기다림 없이 백그라운드로 업로드된다. 사용자는 업로드를 기다리지 않고 다음 페이지를 찍는다 |
| CAP-05 | S06 | 네트워크가 끊겨도 사진을 잃지 않는다 | 업로드에 실패한 사진은 기기에 남아 연결되면 다시 올라간다. 세션이 끝난 뒤(자동 종료 포함)에 올라와도 그 세션의 사진으로 받는다. 같은 사진이 두 번 저장되지 않는다(P-CAP-03). 아직 안 올라간 사진이 있으면 되짚어 보기 마치기와 로그아웃을 기다리게 한다(REV-15, SET-04) |
| CAP-06 | S08, S13 | 사용자는 페이지 번호를 남길 수 있다 | 쪽수 입력은 선택이다. 촬영 중에는 묻지 않고, 되짚어 보기의 사진 카드나 문장 상세에서 쪽수를 눌러 넣거나 고친다. OCR에서 읽은 쪽수가 있으면 미리 채워져 있다. 둘 다 없으면 찍은 순서만 보여 준다. 쪽수는 사진 단위라, 고치면 그 사진에서 나온 문장의 쪽수가 함께 바뀐다 |

## 정책

숫자는 초안이며 개발하며 실제 데이터로 조정한다. 바꾸면 이 표를 먼저 고친다.

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-SES-01 | 동시에 열 수 있는 세션 | 사용자당 1개 | 한 번에 한 권을 읽는다는 가정. 독서 중엔 서재로 나갈 수 없어 화면에서 다른 책을 시작할 일이 없다. 서버는 두 번째 세션을 409로 막는다(기기 두 대 같은 예외 대비) |
| P-SES-02 | 세션 자동 종료 | (확정, 2026-10-30) 시작 후 6시간 | 종이책을 읽는 동안 폰은 잠겨 있어 앱이 "활동"을 알 수 없다. 그래서 활동 시각을 따지지 않고 최대 기한 하나로 단순하게 둔다. 잊은 세션의 읽은 시간은 최대 6시간으로 끊긴다. 열린 세션은 DB 한 줄이라 서버 부담이 없어 넉넉하게 둔다 |
| P-CAP-01 | 촬영 썸네일 표시 시간 | 2.5초(2\~3초 범위) | 다시 찍기를 누를 여유는 주되 다음 촬영을 막지 않는다 |
| P-CAP-02 | 흐림 판정 | 기기에서 선명도 점수가 기준 미만이면 경고 | 서버까지 가기 전에 바로 다시 찍게 한다. 기준값은 시험 촬영으로 정한다 |
| P-CAP-03 | 업로드 재시도 | 연결 복구 시 자동, 사진마다 클라이언트가 만든 고유 키로 중복 방지 | 같은 사진이 두 번 저장되지 않게 한다(idempotency key) |
| P-CAP-04 | 세션당 사진 수 | 최대 50장. 다시 찍기로 교체된 사진은 세지 않는다 | 되짚어 보기가 끝없이 길어지는 것을 막는다. 넘으면 세션을 끝내고 새로 시작하라고 안내 |
| P-CAP-05 | 사진 앱 저장 | (확정) 찍은 사진은 사진 앱(카메라 롤)에 저장하지 않는다. 설정도 두지 않는다 | 책 페이지 사진이 앨범에 쌓이지 않게 하고, 사진 보관함 접근 권한도 필요 없게 한다 |
| P-CAP-06 | 기기 안 사진 보관 | (확정, 숫자는 조정 가능) 앱 전용 폴더에 photoId 이름으로 저장. 업로드 후에도 원본 보기 캐시로 최근 30일 또는 500MB까지 남기고 오래된 것부터 지운다. 로그아웃·책 삭제·다시 찍기 때 해당 사진을 지운다 | 방금 찍은 사진은 서버에서 다시 받지 않는다. 숫자는 개발하며 앱 용량을 보고 조정 |

## 설계 (옛 dev/api/session-capture.md)

# 독서 세션과 사진 업로드 API

- 기획 문서: [`product/features/session-capture.md`](spec.md)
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
- 같은 `Idempotency-Key`로 다시 오면 같은 `photoId`와 새 `uploadUrl`을 준다. 키와 요청 지문은 사진 행에 저장돼 사진이 있는 한 기억되므로(같은 키에 다른 본문이면 `422 IDEMPOTENCY_KEY_REUSED`), 오프라인에서 며칠 쌓여 있던 사진을 나중에 보내도 두 번 저장되지 않는다(CAP-05, [ADR 0010](../../dev/decisions/0010-idempotency.md)).
- **앱에서 하는 전처리**: HEIC를 JPEG(품질 0.7\~0.8)로 바꾸고 긴 변 2048px로 줄인다. 페이지 영역 찾기·기울기 보정(Vision 문서 영역 인식)과 흐림 검사도 앱에서 하고, 점수는 `blurScore`로 보낸다(CAP-03). 보정 전 원본은 올리지 않는다.
- **(실험) `clientOcr`**: 선택 항목. 앱이 Vision으로 인식한 글자와 위치를 같이 보낼 수 있다. `{ "engine": "apple-vision", "engineVersion": "iOS 26.0", "lines": [ { "text": "...", "bbox": [0.08, 0.21, 0.84, 0.03], "confidence": 0.94 } ] }`(bbox는 사진 대비 0\~1 비율). MVP 서버는 이 값을 저장만 하고 자체 OCR을 그대로 돌린다. 두 결과를 비교해 서버 OCR을 건너뛸지 정한다(열린 질문).

## POST /photos/{photoId}/uploaded

본문 없음 → `202 { "photoId": "ph_...", "status": "queued" }`. 서버는 저장소에 파일이 있는지 확인하고(`409 UPLOAD_NOT_FOUND`), 분석 작업을 등록한다. 이미 등록됐으면 현재 상태를 그대로 돌려준다. 세션의 `lastActivityAt`도 이때 갱신된다(기록용. 자동 종료 판단에는 쓰지 않는다).

## PATCH /photos/{photoId}

`{ "pageNumber": 158 }`(1\~9999, `null`이면 지움). 문장 상세(S13)에서 쪽수를 고칠 때 부른다. 쪽수는 사진에 있으므로 같은 사진에서 나온 문장의 쪽수가 함께 바뀐다. 되짚어 보기 중에는 임시 저장(`PUT …/review/photos/{photoId}`)의 `pageNumber`로 보낸다(CAP-06).
