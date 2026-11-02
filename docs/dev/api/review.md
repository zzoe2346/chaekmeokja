# 되짚어 보기 API

- 기획 문서: [`product/features/review.md`](../../product/features/review.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)


문장은 항상 "그 사진의 페이지 문장 목록에서 시작 번호\~끝 번호"로 주고받습니다(`start`, `end`, 0부터). 표시한 문장이든 추천이든 직접 고른 것이든 같은 모양이라, 묶음과 나누기도 번호 범위를 바꾸는 일일 뿐입니다. 진행 중인 선택은 사진마다 임시 저장하고, `complete`에서 한 번에 문장(`HIGHLIGHTS`)으로 확정합니다.

## GET /sessions/{sessionId}/review

```json
{
  "sessionId": "se_6a1p...", "status": "reviewing",
  "progress": { "total": 3, "ready": 2 }, "pollAfterMs": 2000,
  "photos": [
    {
      "photoId": "ph_1...", "shotOrder": 1, "pageNumber": 132, "status": "ready",
      "sentenceCount": 24, "otherSentenceCount": 20,
      "marked": [
        { "start": 1, "end": 1, "text": "질문은 답보다 오래 남는다.", "markType": "highlighter" },
        { "start": 3, "end": 4, "text": "기록은 기억을 대신하지 않는다. 기록은 생각을 다시 시작하게 한다.", "markType": "highlighter" }
      ],
      "recommended": [ { "start": 5, "end": 5, "text": "기록이 생각의 지도가 된다." } ],
      "draft": null
    },
    { "photoId": "ph_3...", "shotOrder": 3, "pageNumber": 158, "status": "low_ocr", "sentenceCount": 0, "otherSentenceCount": 0, "marked": [], "recommended": [], "draft": null }
  ]
}
```

- 사진은 `shotOrder` 순. 분석 중인 사진은 `status: "processing"`이고 배열이 비어 있다. 하나라도 분석 중이면 `pollAfterMs`를 주고, 앱은 그 간격으로 다시 부른다. `ETag`를 주므로 바뀐 게 없으면 `304`(REV-01).
- `marked`는 미리 선택된 채로 보여 줄 묶음이고, 이어 칠한 문장은 서버가 이미 하나로 묶어 준다(REV-02, REV-03, P-REV-01). `recommended`는 최대 2개(P-REV-02)로, LLM이 고른 순위에서 `marked`와 겹치는 문장을 빼고 위에서부터 채운다(`common/architecture.md` "핵심 문장 추천 흐름"). LLM이 실패했으면 빈 배열(P-JOB-03). `marked`가 비어 있으면 앱은 `recommended`를 "이 페이지의 핵심 문장" 레이아웃(큰 카드, 위쪽)으로 보여 준다(REV-06).
- `low_ocr`와 `failed`는 앱에서 같은 "글자를 잘 읽지 못했어요" 화면으로 보여 준다(REV-08). 구분은 통계용.
- `marked`는 워커가 페이지 문장(`page_sentences`)에 남긴 표시 종류와 묶음 번호로 서버가 만든다(결정 D10).
- `otherSentenceCount`는 "이 페이지의 다른 문장 보기 N"의 N이다. 전체 문장 수(`sentenceCount`)에서 카드에 이미 보이는 문장(`marked`, `recommended`)을 뺀 수(REV-14, 결정 D20).
- 사진 이미지(썸네일)는 서버가 만들지 않는다. 앱이 기기에 있는 사진을 줄여 쓰고, 없으면 `GET /photos/{photoId}/image`로 원본을 받아 줄여 캐시한다(결정 D11).
- `draft`는 이전에 저장해 둔 선택. 중간에 닫았다 돌아와도 그대로 이어진다(REV-13).

## GET /photos/{photoId}/sentences

"이 페이지의 다른 문장"을 펼칠 때만 부른다(REV-14). 페이지 전체라 첨 응답에 넣지 않는다.

```json
{ "sentences": [ { "idx": 0, "text": "우리는 답을 찾느라 질문을 잊는다." }, { "idx": 1, "text": "질문은 답보다 오래 남는다.", "marked": true }, { "idx": 5, "text": "기록이 생각의 지도가 된다.", "recommended": true } ] }
```

## GET /photos/{photoId}/image

`{ "url": "https://cdn.../original.jpg", "expiresAt": "..." }`. 원본은 서명된 URL로만 보여 주고 5분 뒤 만료된다(REV-07, REV-10).

앱은 기기에 남아 있는 사진(앱 전용 폴더, P-CAP-06)을 먼저 쓰고, 없을 때만 이 엔드포인트를 부른다. 내려받은 사진도 같은 폴더에 캐시한다. 실제 호출은 다른 기기·재설치 뒤나 오래된 문장의 원본을 볼 때가 대부분이다. 사진 앱에는 저장하지 않는다(P-CAP-05).

## PUT /sessions/{sessionId}/review/photos/{photoId}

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
  "skipped": false,
  "pageNumber": 158
}
```

- 위 예는 3\~4번 묶음을 두 문장으로 나누고(REV-04), 다른 문장 7번을 더한 경우(REV-14). 목록에 없는 문장은 선택을 푸는 것이다.
- `origin`: `marked`(자동 판별), `recommended`, `picked`(다른 문장에서 고름). 저장 때 `detected_by`와 `review_status` 계산에 쓴다(해제율·채택률).
- 범위가 문장 목록 밖이거나 서로 겹치면 `422 INVALID_SELECTION`. 바로 옆 범위를 따로 보내는 것은 사용자가 나눈 것이므로 서버가 합치지 않는다.
- `manualTexts`는 직접 입력한 문장(각 1\~500자, P-REV-04). `low_ocr` 사진에서는 `selections`가 비고 이것만 쓴다(REV-10). 건너뛰기는 `skipped: true`.
- `pageNumber`는 선택. 사진 카드에서 쪽수를 넣거나 고쳤을 때 보내고, 바로 사진(`PAGE_IMAGES.page_number`)에 반영한다(CAP-06). 보내지 않으면 그대로 둔다.
- 글자 고치기는 여기서 받지 않는다. 확정된 뒤 `PATCH /highlights/{id}`로 한다(MY-05, P-MY-02).
- 응답은 `200` + 저장된 `draft`.

## POST /sessions/{sessionId}/review/complete

`Idempotency-Key` 필수. 본문 없음.

```json
// 200
{ "savedCount": 3, "sentenceCount": 4, "highlightIds": ["hl_...", "hl_...", "hl_..."], "next": "action" }
```

- 선택을 한 번도 저장하지 않은 사진은 `marked` 그대로(미리 선택된 상태)를 골랐다고 본다. A안의 기본값이다.
- 보여 줬지만 고르지 않은 표시·추천 문장은 `dismissed`로 저장한다(해제율·채택률 계산용). 트랜잭션 순서와 후속 이벤트는 [ADR 0013](../decisions/0013-review-complete-transaction.md)(잠정).
- 분석 중인 사진이 남아 있으면 `409 REVIEW_NOT_READY`(앱은 마지막 사진에서 기다리게 한다).
- 이미 마친 세션이면 거절하지 않고, 확정된 결과로 같은 모양의 응답(200)을 준다(멱등성 장부가 지워진 뒤에도, ADR 0010).
- 기기에 아직 안 올라간 사진은 서버가 모르므로, 앱이 대기열이 빌 때까지 이 요청을 보내지 않는다(REV-15). 서버는 따로 검사하지 않는다.
- `savedCount`는 남긴 개수(묶음은 1개, P-REV-06), `sentenceCount`는 실제 문장 수. 화면은 `savedCount`를 쓴다.
- 세션은 `done`이 되고, `savedCount`가 0이면 `next: "summary"`로 해보기 화면을 건너뛴다(ACT-01). 문장 임베딩은 이 뒤 비동기로 만든다.
- 끝내지 않은 되짚어 보기는 기한 없이 `reviewing`으로 남는다. 자동 확정·삭제 배치는 없다(P-REV-07).
