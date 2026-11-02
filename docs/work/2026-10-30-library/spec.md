# Spec: 서재와 책

intent: [intent.md](intent.md) · 기준: [`conventions.md`](../../common/conventions.md), [`data-model.md`](../../common/data-model.md)

새로: LIB-01, LIB-03, LIB-04, LIB-05, LIB-06
결번: LIB-02

> 2026-10-30 기획을 옮긴 것이다([ADR 0024](../../dev/decisions/0024-work-folders.md)). 아래 두 절은 옛 `docs/product/features/library.md`와 `docs/dev/api/library.md`를 링크 대상만 고쳐 그대로 옮겼다.

## 요구사항 (옛 product/features/library.md)

# 서재와 책

서재 화면과 책 추가·상세·삭제.

- 개발 문서: [`dev/api/library.md`](spec.md)
- ID와 표기 규칙: [`README.md`](../README.md)

## 사용자 스토리와 완료 기준

| ID | 화면 | 사용자 스토리 | 완료 기준 |
| --- | --- | --- | --- |
| LIB-01 | S03 | 사용자는 서재에서 읽고 있는 책, 오늘의 복습 문장, 최근 남긴 문장, 독서 시작 버튼을 본다 | 책이 없으면 "첫 책을 추가해 보세요" 빈 상태와 책 추가 버튼이 보인다. 복습할 문장이 없으면 복습 카드 자리는 보이지 않는다. 끝내지 않은 되짚어 보기와 고르지 않은 해보기 제안이 있으면 "이어서 하기" 목록이 보인다. 최근 2개만 보이고, 더 있으면 "N개 더 보기"을 눌러 모두 펼친다(REV-13, ACT-07). 아래쪽에 "다 읽은 책 N"이 접힌 채로 있고, 펼쳐서 누르면 책 상세(S15)로 간다 |
| LIB-02 | — | (결번) | 삭제된 ID. 다른 뜻으로 다시 쓰지 않는다 |
| LIB-03 | S04 | 사용자는 제목과 저자를 입력해 책을 추가할 수 있다 | 제목은 필수, 저자는 선택. 같은 제목·저자의 책이 이미 있으면 "이미 서재에 있어요"로 알리고 그 책으로 이동한다 |
| LIB-04 | S15 | 사용자는 책 하나의 독서 기록, 문장, 액션을 모아 볼 수 있다 | 세션 목록(날짜·읽은 시간·문장 수), 이 책의 문장, 이 책에서 나온 액션이 보인다 |
| LIB-05 | S15 | 사용자는 책을 다 읽음으로 표시하거나 삭제할 수 있다 | 다 읽은 책은 서재의 "읽고 있는 책"에서 빠진다. 삭제하면 확인을 거친 뒤 그 책의 사진·문장·액션이 함께 지워진다(P-DATA-02) |
| LIB-06 | S15 | 사용자는 책 정보를 고치고, 다 읽은 책을 다시 읽는 중으로 되돌릴 수 있다 | 제목·저자를 고칠 수 있다(제목 필수, 같은 제목·저자의 다른 책이 있으면 LIB-03과 같이 알린다). 다 읽은 책은 "다시 읽는 중으로"를 누르면 서재의 "읽고 있는 책"으로 돌아온다. 다 읽은 책으로 독서를 시작해도 저절로 돌아온다(SES-01) |

## 설계 (옛 dev/api/library.md)

# 서재와 책 API

- 기획 문서: [`product/features/library.md`](spec.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)


## GET /library

서재 화면을 한 번의 요청으로 그릴 수 있게 묶어 돌려줍니다. 앱을 열 때마다 부르는 요청이라 가장 가벼워야 합니다.

```json
{
  "openSession": { "id": "se_7h2m...", "bookId": "bk_8f3k...", "startedAt": "2026-10-24T00:10:00Z", "photoCount": 3 },
  "pending": [
    { "type": "review", "sessionId": "se_6a1p...", "bookTitle": "[책 제목]", "photoCount": 4, "remainingPhotoCount": 1, "endedAt": "2026-10-23T12:40:00Z" },
    { "type": "action", "sessionId": "se_5k0z...", "bookTitle": "[책 제목]", "suggestionCount": 3, "endedAt": "2026-10-22T13:10:00Z" }
  ],
  "pendingTotal": 2,
  "finishedBookCount": 2,
  "readingBooks": [
    { "id": "bk_8f3k...", "title": "[책 제목]", "author": "[저자]", "highlightCount": 12, "lastReadAt": "2026-10-23T12:40:00Z" }
  ],
  "todayReview": { "reviewId": "rv_2c9...", "highlight": { "id": "hl_...", "text": "질문은 답보다 오래 남는다", "bookTitle": "[책 제목]", "page": 132, "savedAt": "2026-10-21T13:02:00Z" } },
  "recentHighlights": [ { "id": "hl_...", "text": "습관은 의지보다 환경이 만든다" } ]
}
```

- `openSession`이 있으면 앱은 서재 대신 바로 독서 중 화면(S05)으로 간다(SES-01). 없으면 `null`.
- `pending`은 "이어서 하기" 목록이다. 세션이 끝난 시각 최근 순이고, 없으면 빈 배열. 기한 없이 남는다(P-REV-07).
  - `type: "review"`: `reviewing` 세션. 누르면 되짚어 보기(S08)를 이어 간다(SES-04, REV-13). `remainingPhotoCount`는 아직 임시 저장이 없는 사진 수(= 아직 넘겨 보지 않은 사진)로, 서재의 "N장 남음"에 쓴다(결정 D06).
  - `type: "action"`: 되짚어 보기를 마쳤지만 해보기 `finish`를 안 한 세션(`proposed` 제안이 남음). 누르면 `POST /sessions/{id}/action-suggestions`로 같은 제안을 다시 받아 S10을 연다. LLM을 다시 부르지 않는다(ACT-07). 별도 세션 상태는 두지 않고 "세션 `done` + `proposed`가 있음"으로 판단한다.
  - 목록이 길어질 수 있어 최대 20개만 주고, 그 이상은 `pendingTotal`로 개수만 준다. 앱은 처음에 2개만 보이고 "N개 더 보기"으로 펼친다(LIB-01). `pendingTotal`은 항상 준다.
- `finishedBookCount`는 서재 아래 "다 읽은 책 N"에 쓴다. 목록은 `GET /books?status=finished`(LIB-01).
- `readingBooks`가 비면 앱은 "첫 책을 추가해 보세요"를 보여 준다. `todayReview`는 남긴 문장이 없으면 `null`이고, 알림 설정과 상관없이 내려준다(RVW-04).
- `todayReview`는 하루에 하나로 고정된다. 푸시에 담긴 문장과 같은 것을 준다(P-RVW-03). 그날 그 문장을 지웠으면 `null`이다(다른 문장으로 바꾸지 않는다).

## POST /books

`{ "title": "[책 제목]", "author": "[저자]" }` → `201` + 책. 제목은 1\~100자 필수, 저자는 선택. 앞뒤 공백과 대소문자를 무시하고 제목·저자가 같은 책이 있으면 `409 BOOK_DUPLICATE` + `details: { "bookId": "bk_..." }`. 앱은 그 책으로 이동한다(LIB-03).

## GET /books · GET /books/{bookId}

- 목록: `?status=reading|finished`, 마지막으로 읽은 순서, 커서 페이지.
- 상세: 책 정보 + `sessions`(날짜, 읽은 분, 남긴 개수) + `highlightCount`, `actionCount`. 문장과 해보기 목록은 각각 `GET /highlights?bookId=`, `GET /actions?bookId=`로 따로 부른다(LIB-04).

## PATCH /books/{bookId} · DELETE /books/{bookId}

- PATCH: `{ "title", "author", "status" }` 중 보낸 것만. `status`는 `finished` 또는 `reading`. `finished`로 바꾸면 서재의 읽는 책에서 빠지고, `reading`으로 되돌리면 다시 들어온다. 제목·저자를 바꿔 다른 책과 같아지면 `409 BOOK_DUPLICATE`(LIB-05, LIB-06).
- DELETE: `204`. 진행 중인 세션이 있는 책은 `409 BOOK_HAS_OPEN_SESSION`. 사진·문장·해보기는 함께 지우고, 저장소의 사진 파일은 뒤에서 지운다(LIB-05, P-DATA-02).
