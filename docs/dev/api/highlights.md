# 내 문장 API

- 기획 문서: [`product/features/highlights.md`](../../product/features/highlights.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)

## GET /highlights

`?bookId=&q=&cursor=&limit=`. 최근에 남긴 순서. `q`는 문장 본문(고친 글자가 있으면 그것)·책 제목·저자에서 찾는다(MY-01, MY-02). 첫 버전은 PostgreSQL `pg_trgm` 인덱스로 부분 일치 검색을 하고, 형태소 검색은 필요할 때 본다.

```json
{
  "items": [
    { "id": "hl_...", "text": "질문은 답보다 오래 남는다.", "sentenceCount": 1, "book": { "id": "bk_...", "title": "[책 제목]" }, "page": 132, "markType": "highlighter", "savedAt": "..." }
  ],
  "nextCursor": "eyJ..."
}
```

목록은 본문을 다 내려주고 4줄 자르기는 앱이 한다. `text`는 고친 글자가 있으면 그것, 없으면 원문.

## GET /highlights/{highlightId}

목록 항목 + `originalText`(OCR 원문), `editMethod`(`null`·`manual`·`ai`), `photoId`(원본은 `GET /photos/{photoId}/image`, 쪽수는 `PATCH /photos/{photoId}`로 고침), `actions`(이 문장에서 나온 해보기). 직접 입력한 문장은 `markType: "manual"`이고 `originalText`가 없다(MY-03).

## GET /highlights/{highlightId}/similar

`{ "items": [ { "id": "hl_...", "text": "...", "bookId": "bk_...", "bookTitle": "...", "page": 171, "score": 0.83 } ] }`. 앱은 `bookId`로 "같은 책"을 판단해 "같은 책, 171쪽"처럼 보여 준다(결정 D19). pgvector 코사인 유사도 상위 3개, 기준 미만은 빼고 빈 배열이면 앱이 영역을 숨긴다. 임베딩이 아직 없는 문장(방금 남긴 것)도 빈 배열(MY-04, P-MY-01).

## PATCH /highlights/{highlightId} · DELETE

- PATCH: `{ "editedText": "...", "editMethod": "manual" | "ai" }`. AI 교정 결과를 적용했으면 `ai`, 직접 고쳤거나 AI 결과를 다시 손봤으면 `manual`. 1자 이상, 빈 문구는 `422 VALIDATION_FAILED`. `editedText: null`이면 원문으로 되돌린다. 원문(`text`)은 바꾸지 않는다. 글자를 고치면 임베딩을 다시 만든다(MY-05, P-MY-02).
- DELETE: `204`. 소프트 삭제(`deleted_at`)라 목록·검색·비슷한 문장·복습 후보에서 빠지고, 계정 삭제 때 실제로 지워진다(결정 D17). 복습 대상에서 빠지고, 이 문장에서 나온 해보기는 남되 출처가 "지운 문장"으로 표시된다. 오늘의 문장(`REVIEWS`의 오늘 행)이면 그날은 복습 없음(서재 `todayReview: null`, 푸시 안 보냄, P-RVW-03).

## POST /highlights/{highlightId}/ai-correction

"AI로 고치기"(MY-05). 본문 없음. 지금 보이는 글자(고친 글자가 있으면 그것)를 LLM에 보내 고친 결과를 돌려주기만 하고 **저장하지 않는다.** 앱은 바뀐 부분을 강조해 보여 주고, 사용자가 "적용"을 누르면 위 PATCH(`editMethod: "ai"`)를 부른다.

```json
// 200
{ "suggestedText": "기록은 기억을 대신하지 않는다.", "changed": true, "promptVersion": "fix-v1" }
```

- 바꿀 것이 없으면 `changed: false`이고 `suggestedText`는 지금 글자와 같다.
- LLM에는 그 문장과 같은 사진의 앞뒤 문장(`PAGE_SENTENCES`)을 맥락으로 준다. 원문과 지나치게 다르면(글자 수 차이 등, 기준은 개발 중에 정함) 결과를 버리고 `changed: false`로 돌려준다. 뜻이 바뀌는 것을 막기 위해서다.
- 제한 시간 10초. 실패하면 `503 AI_CORRECTION_UNAVAILABLE`, 앱은 "지금은 고치지 못했어요"를 보여 준다. LLM을 부르는 요청이라 따로 요청 제한을 건다(`conventions.md`).
- 직접 입력한 문장(`markType: "manual"`)에도 쓸 수 있다.
